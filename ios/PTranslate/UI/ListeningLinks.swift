import Observation
import SwiftUI

/// The page a listening link opens: the website's /n/<language>/<token>, in the listener's language when the app has
/// words in it, and otherwise in English. It always opens in a browser: the app does not claim these addresses.
func listeningPage(token: String, in language: Language) -> URL {
    Brand.website.appending(path: "n").appending(path: language.forWords.tag).appending(path: token)
}

/// What goes with the link, in the listener's language.
func listeningMessage(in language: Language) -> String {
    String(
        localized: "I said this in my language. Hear it in yours, in my own voice:",
        bundle: language.forWords.appWords
    )
}

private extension Language {
    /// This language, or English when the app has no words in it.
    var forWords: Language { appWords == nil ? .english : self }
}

/// The user's links that still work, each with a way to stop it.
@MainActor
@Observable
final class ListeningLinksViewModel {
    private(set) var links: [ListeningLink] = []
    private(set) var loading = true
    private(set) var problem: String?

    @ObservationIgnored private let client: LinksClient
    @ObservationIgnored private let onStopped: (ListeningLink.ID) -> Void

    /// - Parameter onStopped: told of each link stopped, so that it is not offered again.
    init(client: LinksClient, onStopped: @escaping (ListeningLink.ID) -> Void) {
        self.client = client
        self.onStopped = onStopped
    }

    func load() async {
        do {
            links = try await client.working()
            problem = nil
        } catch is CancellationError {
        } catch {
            problem = String(localized: "This list couldn't be loaded just now.")
        }
        loading = false
    }

    func stop(_ link: ListeningLink) async {
        do {
            try await client.stop(id: link.id)
        } catch let error as BackendError where error.code == "link_not_found" {
            // It ended by itself, or was stopped from another phone: as good as stopped.
        } catch {
            problem = String(localized: "The link couldn't be stopped just now.")
            return
        }
        links.removeAll { $0.id == link.id }
        problem = nil
        onStopped(link.id)
    }
}

struct ListeningLinksScreen: View {
    @State private var viewModel: ListeningLinksViewModel

    init(client: LinksClient, onStopped: @escaping (ListeningLink.ID) -> Void) {
        _viewModel = State(initialValue: ListeningLinksViewModel(client: client, onStopped: onStopped))
    }

    var body: some View {
        List {
            if let problem = viewModel.problem {
                Notice(text: problem).listRowBackground(Color.clear)
            }
            if !viewModel.links.isEmpty {
                Section {
                    ForEach(viewModel.links) { link in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: link.text)
                                    .textRole(.body).foregroundStyle(Palette.ink)
                                    .lineLimit(2)
                                    .environment(\.locale, Locale(identifier: link.language.tag))
                                Text(verbatim: link.language.localName)
                                    .textRole(.micro).foregroundStyle(Palette.ink2)
                                Text("Works until \(link.expiresAt.formatted(date: .abbreviated, time: .shortened))")
                                    .textRole(.micro).foregroundStyle(Palette.ink2)
                            }
                            Spacer(minLength: 0)
                            Button("Stop") { Task { await viewModel.stop(link) } }
                                .buttonStyle(.bordered)
                                .tint(Palette.glaze)
                        }
                    }
                } footer: {
                    Text("Anyone who has one of these links can listen until it ends. Stop one, and it no longer works.")
                        .textRole(.micro).foregroundStyle(Palette.ink2)
                }
                .listRowBackground(Palette.surface)
            }
        }
        .overlay {
            if !viewModel.loading && viewModel.links.isEmpty && viewModel.problem == nil {
                Text("No links are working now. Make one in Face to face, with Share in your voice.")
                    .textRole(.body).foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }
        }
        .textRole(.body)
        .foregroundStyle(Palette.ink)
        .scrollContentBackground(.hidden)
        .background(Palette.ground)
        .navigationTitle("Listening links")
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
    }
}
