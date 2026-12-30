import Foundation
import Testing
@testable import PTranslate

/// When the feed says the connection is lost, and when it connects again.
@MainActor
struct RoomFeedTests {
    private let server = StubServer()
    private let ready = StubServer.Response.events("event: ready\ndata: {}\n\n")
    private nonisolated static let quietDrop = Duration.seconds(3)

    private func feed(sleep: @escaping @Sendable (Duration) async throws -> Void) -> RoomFeed {
        RoomFeed(
            rooms: RoomsClient(rest: Rest(baseURL: server.baseURL, session: server.session, token: { "tok" }, sessionEnded: {})),
            sleep: sleep
        )
    }

    private nonisolated static func forever() async throws {
        try await Task.sleep(for: .seconds(3600))
    }

    @Test(.timeLimit(.minutes(1))) func aShortDropPassesWithoutANotice() async {
        server.enqueue(.dropAfterRequest)
        server.enqueue(ready)
        let feed = feed { duration in
            if duration == Self.quietDrop { try await Self.forever() }
            try await Task.sleep(for: .milliseconds(10))
        }

        for await change in feed.changes() {
            #expect(change == .ready)
            break
        }

        #expect(server.requestCount >= 2)
        #expect(feed.connected)
    }

    @Test(.timeLimit(.minutes(1))) func aLongerDropIsSaid() async throws {
        server.enqueue(.dropAfterRequest)
        let feed = feed { duration in
            if duration != Self.quietDrop { try await Self.forever() }
        }

        let changes = feed.changes()
        while feed.connected { try await Task.sleep(for: .milliseconds(10)) }

        #expect(server.requestCount == 1)
        withExtendedLifetime(changes) {}
    }

    @Test(.timeLimit(.minutes(1))) func comingBackToTheAppConnectsWithoutWaiting() async throws {
        server.enqueue(.dropAfterRequest)
        server.enqueue(ready)
        // Neither the wait before trying again nor the notice ever comes.
        let feed = feed { _ in try await Self.forever() }
        let changes = feed.changes()
        while server.requestCount < 1 { try await Task.sleep(for: .milliseconds(10)) }

        feed.pause()
        feed.resume()

        for await change in changes {
            #expect(change == .ready)
            break
        }
        #expect(feed.connected)
    }
}
