import Foundation
import Testing
@testable import PTranslate

/// Invitations in the listener's language (ADR 0038): their links, their words, and the IDs read back from links and
/// codes. Android takes the same cases in milestone 22.
struct InvitationTests {
    private let site = Brand.website.absoluteString

    @Test func anInvitationLinksToThePageInTheListenersLanguage() {
        #expect(inviteLink("rosa.lm", in: Language("yo")).absoluteString == "\(site)/i/yo/rosa.lm")
        #expect(inviteLink("rosa.lm", in: Language("zh")).absoluteString == "\(site)/i/zh/rosa.lm")
        #expect(addLink("rosa.lm").absoluteString == "\(site)/add/rosa.lm")
    }

    @Test func theMessageIsInTheListenersLanguageWhateverThePhones() {
        let spanish = inviteMessage(from: "Rosa", handle: "rosa.lm", in: .spanish)
        #expect(spanish.hasPrefix("Hola, soy Rosa. Hablemos en \(Brand.name):"))
        #expect(spanish.hasSuffix("añádeme: @rosa.lm"))

        let english = inviteMessage(from: "Rosa", handle: "rosa.lm", in: .english)
        #expect(english.hasPrefix("Hi, it's Rosa. Let's talk on \(Brand.name):"))
        #expect(english.hasSuffix("add me: @rosa.lm"))

        // Chinese is the app's simplified characters.
        #expect(inviteMessage(from: "Rosa", handle: "rosa.lm", in: Language("zh")).hasPrefix("你好，我是 Rosa。"))
    }

    @Test func anInvitationCanBeInEveryLanguageTheAppIsWrittenIn() {
        let languages = Language.withAppWords
        #expect(languages.count == 21)
        #expect(languages.contains(.english))
        #expect(languages.contains(Language("zh")))
        #expect(!languages.contains(Language("zh-Hans")))
        #expect(languages.allSatisfy { $0.appWords != nil })
    }

    @Test(arguments: [
        ("shinar://add/Rosa.LM", "rosa.lm"),
        ("shinar://add/rosa/", "rosa"),
        ("{site}/i/es/Rosa.LM", "rosa.lm"),
        ("{site}/add/rosa", "rosa"),
        ("{site}/add/rosa/", "rosa"),
        ("  {site}/i/yo/rosa  ", "rosa"),
    ])
    func aCodeOrLinkOfOursGivesItsID(raw: String, id: String) {
        #expect(handle(fromCode: raw.replacingOccurrences(of: "{site}", with: site)) == id)
    }

    @Test(arguments: [
        "https://example.com/rosa",
        "https://example.com/i/es/rosa",
        "shinar://add/",
        "shinar://rooms/rosa",
        "{site}/i/es",
        "{site}/privacy",
        "{site}/add/",
        "{site}/i/es/rosa/more",
        "hello",
    ])
    func anythingElseGivesNoID(raw: String) {
        #expect(handle(fromCode: raw.replacingOccurrences(of: "{site}", with: site)) == nil)
    }

    @Test func aLinkOnPlainHTTPIsNotOurs() throws {
        let plain = try #require(URLComponents(url: addLink("rosa"), resolvingAgainstBaseURL: false))
        var http = plain
        http.scheme = "http"
        #expect(handle(fromCode: try #require(http.url).absoluteString) == nil)
    }
}
