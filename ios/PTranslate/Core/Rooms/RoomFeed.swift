import Foundation
import Observation

/// The stream of changes to the user's rooms, kept open while any screen listens and reopened when it drops,
/// waiting longer after each failure. One connection serves every screen. It is closed while the app is in the
/// background, where iOS would cut it anyway, and opened afresh on the way back.
@MainActor
@Observable
final class RoomFeed {
    /// False once the stream has been down for a few seconds, for the "Reconnecting" notice. A shorter drop passes
    /// without a word: nothing is lost, since the screens fetch again when it is back.
    private(set) var connected = true

    @ObservationIgnored private let rooms: RoomsClient
    @ObservationIgnored private let sleep: @Sendable (Duration) async throws -> Void
    @ObservationIgnored private var listeners: [UUID: AsyncStream<RoomChange>.Continuation] = [:]
    /// Owned by the feed: started with the first listener, cancelled after the last.
    @ObservationIgnored private var connection: Task<Void, Never>?
    /// Owned by the feed: waits out a short drop before the notice.
    @ObservationIgnored private var notice: Task<Void, Never>?
    @ObservationIgnored private var paused = false

    private static let quietDrop = Duration.seconds(3)

    init(rooms: RoomsClient, sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.rooms = rooms
        self.sleep = sleep
    }

    /// The changes, for one screen. Stop iterating, and it stops listening.
    func changes() -> AsyncStream<RoomChange> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(of: RoomChange.self, bufferingPolicy: .bufferingNewest(32))
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.stopListening(id) }
        }
        listeners[id] = continuation
        if connection == nil && !paused { connect() }
        return stream
    }

    /// The app went to the background.
    func pause() {
        paused = true
        disconnect()
    }

    /// The app is back: connect at once, whatever the wait had grown to.
    func resume() {
        guard paused else { return }
        paused = false
        if !listeners.isEmpty { connect() }
    }

    private func stopListening(_ id: UUID) {
        listeners[id] = nil
        if listeners.isEmpty { disconnect() }
    }

    private func disconnect() {
        connection?.cancel()
        connection = nil
        notice?.cancel()
        notice = nil
    }

    private func dropped() {
        guard connected, notice == nil else { return }
        notice = Task { [weak self, sleep] in
            do { try await sleep(Self.quietDrop) } catch { return }
            guard !Task.isCancelled else { return }
            self?.connected = false
        }
    }

    private func restored() {
        notice?.cancel()
        notice = nil
        connected = true
    }

    private func connect() {
        connection = Task { [weak self, rooms, sleep] in
            var attempt = 0
            while !Task.isCancelled {
                do {
                    for try await change in try await rooms.changes() {
                        if change == .ready {
                            attempt = 0
                            self?.restored()
                        }
                        self?.broadcast(change)
                    }
                } catch is CancellationError {
                    return
                } catch {
                    // Reopened below, like a stream the server closed.
                }
                // Closed by the feed itself, not dropped.
                guard !Task.isCancelled else { return }
                self?.dropped()
                do {
                    try await sleep(.milliseconds(min(30_000, 1000 << min(attempt, 5))))
                } catch {
                    return
                }
                attempt += 1
            }
        }
    }

    private func broadcast(_ change: RoomChange) {
        for listener in listeners.values {
            listener.yield(change)
        }
    }
}
