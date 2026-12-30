import Foundation
import Testing
@testable import PTranslate

@MainActor
struct KeptVoiceRestorerTests {
    private let server = StubServer()
    private let voice = FakeVoiceStore()
    private let kept = speech(seconds: 12)

    private func signedInAccount() -> Account {
        let session = Session(token: "tok", profile: Profile(id: "u1", displayName: "Ada", handle: "ada", language: "en"))
        return testAccount(server: server, store: MemorySessionStore(session), progress: MemoryProgress(.done))
    }

    private func enqueueKeptVoice() {
        server.enqueue(.json(status: 200, body: #"{"consent_version":"2026-10-31","consented_at":"2026-11-11T04:51:34Z"}"#))
    }

    @Test func theKeptVoiceComesBackToAPhoneWithoutIt() async {
        enqueueKeptVoice()
        server.enqueue(.data(status: 200, body: kept.wavData()))
        let restorer = KeptVoiceRestorer(account: signedInAccount(), voice: voice)

        #expect(await restorer.restore())
        #expect(voice.saved == kept)
        #expect(server.requests.map(\.path) == ["/v1/me/voice", "/v1/me/voice/audio"])
    }

    @Test func aFetchThatWasCutOffIsTriedAgain() async {
        enqueueKeptVoice()
        server.enqueue(.dataThenDrop(status: 200, body: kept.wavData().prefix(1_000)))
        enqueueKeptVoice()
        server.enqueue(.data(status: 200, body: kept.wavData()))
        let restorer = KeptVoiceRestorer(account: signedInAccount(), voice: voice)

        #expect(await restorer.restore() == false)
        #expect(voice.saved == nil)
        #expect(await restorer.restore())
        #expect(voice.saved == kept)
    }

    @Test func aVoiceAlreadyOnThePhoneIsNotFetched() async throws {
        try await voice.save(speech(seconds: 15))
        #expect(await KeptVoiceRestorer(account: signedInAccount(), voice: voice).restore())
        #expect(server.requestCount == 0)
    }

    @Test func someoneWithNoVoiceIsAskedAboutOnce() async {
        server.enqueue(.json(status: 404, body: #"{"error":{"code":"no_voice","message":"no voice has been recorded"}}"#))
        let restorer = KeptVoiceRestorer(account: signedInAccount(), voice: voice)

        #expect(await restorer.restore() == false)
        #expect(await restorer.restore() == false)
        #expect(server.requestCount == 1)
    }

    @Test func aVoiceThatArrivesAfterSigningOutIsNotKept() async {
        let account = signedInAccount()
        let wav = kept.wavData()
        server.respond { request in
            guard request.path.hasSuffix("/audio") else {
                return .json(status: 200, body: #"{"consent_version":"2026-10-31","consented_at":"2026-11-11T04:51:34Z"}"#)
            }
            DispatchQueue.main.sync { MainActor.assumeIsolated { account.forget() } }
            return .data(status: 200, body: wav)
        }

        #expect(await KeptVoiceRestorer(account: account, voice: voice).restore() == false)
        #expect(voice.saved == nil)
    }

    @Test func signedOutNothingIsAsked() async {
        #expect(await KeptVoiceRestorer(account: testAccount(server: server), voice: voice).restore() == false)
        #expect(server.requestCount == 0)
    }
}
