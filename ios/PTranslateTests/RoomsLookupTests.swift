import Testing
@testable import PTranslate

/// Looking someone up by their ID in Add someone: what is said before anything is asked of the server.
@MainActor
struct RoomsLookupTests {
    private let server = StubServer()

    private func viewModel() -> RoomsViewModel {
        let rooms = RoomsClient(rest: Rest(baseURL: server.baseURL, session: server.session, token: { "tok" }, sessionEnded: {}))
        return RoomsViewModel(client: rooms, account: testAccount(server: server), feed: RoomFeed(rooms: rooms))
    }

    @Test func somethingThatCannotBeAnIDSaysWhy() {
        let viewModel = viewModel()
        viewModel.lookupChanged("test2@shinar.test")
        #expect(viewModel.lookup == .notFound("Only letters, numbers, dots and underscores."))
        #expect(server.requests.isEmpty)
    }

    @Test func anIDStillBeingTypedWaitsQuietly() {
        let viewModel = viewModel()
        viewModel.lookupChanged("@ros")
        #expect(viewModel.lookup == .searching)
        viewModel.lookupChanged("r")
        #expect(viewModel.lookup == .idle)
    }

    @Test func anIDTooLongSaysWhy() {
        let viewModel = viewModel()
        viewModel.lookupChanged(String(repeating: "a", count: Handles.max + 1))
        #expect(viewModel.lookup == .notFound("At most \(Handles.max) characters."))
    }
}
