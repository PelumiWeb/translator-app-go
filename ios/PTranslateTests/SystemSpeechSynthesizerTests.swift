import AVFAudio
import Foundation
import Synchronization
import Testing
@testable import PTranslate

/// Runs the phone's real speech synthesizer, which works in the simulator too. The tests speak aloud briefly.
/// The time limits are long because a simulator that has just started can take minutes to load its first voice.
@Suite(.serialized)
struct SystemSpeechSynthesizerTests {
    private let synthesizer = SystemSpeechSynthesizer()

    @Test(.timeLimit(.minutes(5)))
    func speaksAndReturnsWhenFinished() async throws {
        let started = Mutex<[SpeechVoice]>([])

        // Returning at all, without an error, is the result: a voice was found and the utterance reported done.
        try await synthesizer.speak("Good morning.", language: .english, onStart: { voice in started.withLock { $0.append(voice) } })

        #expect(started.withLock { $0 } == [.phone], "reported as started once, in the phone's voice")
    }

    @Test(.timeLimit(.minutes(5)))
    func stopEndsALongUtteranceEarly() async throws {
        let long = String(repeating: "This sentence is repeated many times. ", count: 40) // about a minute of speech
        let (starts, start) = AsyncStream<Void>.makeStream()

        async let speaking: Void = synthesizer.speak(long, language: .english, onStart: { _ in start.finish() })
        for await _ in starts {} // until it can be heard
        let stopped = ContinuousClock.now
        synthesizer.stop()
        try await speaking

        let elapsed = ContinuousClock.now - stopped
        #expect(elapsed < .seconds(15), "speaking went on for \(elapsed) after stop")
    }

    @Test func aLanguageWithNoVoiceIsReported() async {
        // Klingon: a valid language tag that no phone ships a voice for.
        await #expect(throws: SpeechError(message: "This iPhone has no voice for Klingon")) {
            try await synthesizer.speak("nuqneH", language: Language("tlh"))
        }
    }

    @Test func speaksALanguageInTheVoiceOfItsDefaultRegion() throws {
        let english = try #require(SystemSpeechSynthesizer.voice(for: .english))
        let spanish = try #require(SystemSpeechSynthesizer.voice(for: .spanish))

        #expect(english.language == "en-US")
        #expect(spanish.language == "es-ES")
    }
}
