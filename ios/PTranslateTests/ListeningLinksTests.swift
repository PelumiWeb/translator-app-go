import Foundation
import Testing
@testable import PTranslate

/// Listening links: over the wire, the page they open, and sharing one from Face to face (ADR 0042).
@MainActor
struct ListeningLinksTests {
    private let server = StubServer()
    private let client: LinksClient

    init() {
        client = LinksClient(rest: Rest(baseURL: server.baseURL, session: server.session, token: { "tok" }, sessionEnded: {}))
    }

    private let link = #"{"id":"l-1","token":"tOk-en_1","lang":"es","text":"hola","created_at":"2026-12-29T09:00:00.5Z","expires_at":"2027-01-05T09:00:00.5Z"}"#

    @Test func aLinkIsMadeFromTheJobThatSpoke() async throws {
        server.enqueue(.json(status: 201, body: link))
        let made = try await client.create(jobID: "job-1")
        #expect(made.token == "tOk-en_1" && made.language == Language("es") && made.text == "hola")
        #expect(server.requests.first?.path == "/v1/listening-links")
        #expect(server.requests.first?.method == "POST")
    }

    @Test func thePageIsInTheListenersLanguageOrInEnglish() {
        let site = Brand.website.absoluteString
        #expect(listeningPage(token: "tOk-en_1", in: Language("es")).absoluteString == site + "/n/es/tOk-en_1")
        #expect(listeningPage(token: "t", in: Language("zh")).absoluteString == site + "/n/zh/t")
        #expect(listeningPage(token: "t", in: Language("is")).absoluteString == site + "/n/en/t", "the app has no Icelandic")
        #expect(listeningMessage(in: Language("is")) == "I said this in my language. Hear it in yours, in my own voice:")
        #expect(listeningMessage(in: Language("es")) != listeningMessage(in: .english))
        // It opens a browser, never Add someone.
        #expect(handle(fromCode: site + "/n/es/tOk-en_1") == nil)
    }

    @Test func aStoppedLinkLeavesTheListAndIsNotOfferedAgain() async {
        var stopped: [String] = []
        let viewModel = ListeningLinksViewModel(client: client) { stopped.append($0) }
        server.enqueue(.json(status: 200, body: #"{"links":[\#(link)]}"#))
        await viewModel.load()
        #expect(viewModel.links.map(\.id) == ["l-1"])

        server.enqueue(.json(status: 500, body: #"{"error":{"code":"internal","message":"no"}}"#))
        await viewModel.stop(viewModel.links[0])
        #expect(viewModel.links.count == 1 && viewModel.problem != nil && stopped.isEmpty)

        // One that has ended by itself is as good as stopped.
        server.enqueue(.json(status: 404, body: #"{"error":{"code":"link_not_found","message":"no such link"}}"#))
        await viewModel.stop(viewModel.links[0])
        #expect(viewModel.links.isEmpty && viewModel.problem == nil && stopped == ["l-1"])
    }

    @Test func aClipsLinkGoesWithTheClip() {
        let clip = SpokenClip()
        let audio = PCMAudio(samples: [0, 0])
        clip.keep(audio, language: Language("es"), jobID: "job-1")
        clip.link = ListeningLink(id: "l-1", token: "t", language: Language("es"), text: "hola", expiresAt: .distantFuture)
        clip.linkStopped(id: "another")
        #expect(clip.link != nil)
        clip.linkStopped(id: "l-1")
        #expect(clip.link == nil)
        clip.link = ListeningLink(id: "l-2", token: "t", language: Language("es"), text: "hola", expiresAt: .distantFuture)
        clip.keep(audio, language: Language("es"), jobID: "job-2")
        #expect(clip.link == nil && clip.jobID == "job-2")
    }
}
