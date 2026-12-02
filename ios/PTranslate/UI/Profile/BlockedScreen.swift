import Observation
import SwiftUI

/// The people the user has blocked, each with a way to unblock.
@MainActor
@Observable
final class BlockedViewModel {
    private(set) var people: [BlockedPerson] = []
    private(set) var loading = true
    private(set) var problem: String?

    @ObservationIgnored private let client: RoomsClient

    init(client: RoomsClient) {
        self.client = client
    }

    func load() async {
        do {
            people = try await client.blocked()
            problem = nil
        } catch is CancellationError {
        } catch {
            problem = String(localized: "This list couldn't be loaded just now.")
        }
        loading = false
    }

    func unblock(_ person: BlockedPerson) async {
        do {
            try await client.unblock(userID: person.id)
            people.removeAll { $0.id == person.id }
            problem = nil
        } catch {
            problem = String(localized: "\(person.profile.shownName) couldn't be unblocked just now.")
        }
    }
}

struct BlockedScreen: View {
    @State private var viewModel: BlockedViewModel

    init(client: RoomsClient) {
        _viewModel = State(initialValue: BlockedViewModel(client: client))
    }

    var body: some View {
        List {
            if let problem = viewModel.problem {
                Notice(text: problem).listRowBackground(Color.clear)
            }
            Section {
                ForEach(viewModel.people) { person in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(person.profile.shownName).textRole(.bodyStrong).foregroundStyle(Palette.ink)
                            if !person.profile.handle.isEmpty {
                                Text("@\(person.profile.handle)").textRole(.micro).foregroundStyle(Palette.ink2)
                            }
                        }
                        Spacer()
                        Button("Unblock") { Task { await viewModel.unblock(person) } }
                            .buttonStyle(.bordered)
                            .tint(Palette.glaze)
                    }
                }
            } footer: {
                Text("Neither of you can send messages to the other until you unblock them. They aren't told.")
                    .textRole(.micro).foregroundStyle(Palette.ink2)
            }
            .listRowBackground(Palette.surface)
        }
        .overlay {
            if !viewModel.loading && viewModel.people.isEmpty && viewModel.problem == nil {
                Text("You haven't blocked anyone.").textRole(.body).foregroundStyle(Palette.ink2)
            }
        }
        .textRole(.body)
        .foregroundStyle(Palette.ink)
        .scrollContentBackground(.hidden)
        .background(Palette.ground)
        .navigationTitle("Blocked people")
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
    }
}
