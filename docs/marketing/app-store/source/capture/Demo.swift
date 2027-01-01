// Only for taking the App Store's pictures and preview. capture/prepare.py puts this file in a throwaway copy of the
// app, which it points at capture/server.py; it is never part of the app itself. The screens, view models and
// networking are the app's own. What is replaced: the microphone, the speaker, and the engines behind the seams.
import SwiftUI

enum Demo {
    /// Which scene to play, from the SHOT environment variable.
    static let shot = ProcessInfo.processInfo.environment["SHOT"] ?? "chats"
    @MainActor static weak var room: RoomViewModel?

    static let words: [(en: String, es: String)] = [
        ("Abuela, I got the job! I start in September, so August is perfect.", "¡Abuela, conseguí el trabajo! Empiezo en septiembre, así que agosto es perfecto."),
        ("Have you eaten anything, Grandma? I came straight from the airport.", "¿Ya comiste algo, abuela? Vine directo del aeropuerto."),
    ]
    static var said: (en: String, es: String) { shot.hasPrefix("face") ? words[1] : words[0] }
}

struct DemoSession: SessionStore {
    func load() -> Session? {
        Session(token: "demo", profile: Profile(id: "mateo", displayName: "Mateo", handle: "mateo", language: "en", servicesConsent: servicesConsentVersion))
    }
    func save(_ session: Session) {}
    func clear() {}
}

final class DemoProgress: OnboardingProgress {
    var step: OnboardingStep = Demo.shot == "voice" ? .voice : .done
}

final class DemoRecorder: AudioRecorder {
    func start() throws -> any Recording { DemoRecording() }
}

/// A made-up voice: loud and quiet the way speech is, in syllables, words and breaths.
private func loudness(_ t: Double) -> Double {
    let syllables = abs(sin(t * 9.2)) * 0.55 + abs(sin(t * 5.3 + 1)) * 0.45
    let phrase = 0.55 + 0.45 * sin(t * 1.9 + 0.6)
    return min(max(syllables * phrase + 0.4, 0.45), 1)
}

final class DemoRecording: Recording {
    private let began = Date.now
    var level: Float { Float(loudness(Date.now.timeIntervalSince(began))) }
    func pause() {}
    func resume() {}
    func cancel() {}
    func stop() -> PCMAudio {
        let count = Int(Date.now.timeIntervalSince(began) * 16_000)
        return PCMAudio(samples: (0..<max(count, 16_000)).map { i in
            let t = Double(i) / 16_000
            return Int16(9_000 * loudness(t) * sin(t * 1_100))
        })
    }
}

final class DemoPlayer: AudioPlayer {
    private var playing: Task<Void, Never>?
    func play(_ audio: PCMAudio) async throws {
        let task = Task { _ = try? await Task.sleep(for: audio.duration) }
        playing = task
        await task.value
    }
    func stop() { playing?.cancel() }
}

struct DemoTranscriber: Transcriber {
    func transcribe(_ audio: PCMAudio, language: Language) -> AsyncThrowingStream<TranscriptEvent, any Error> {
        AsyncThrowingStream { events in
            let task = Task {
                let words = Demo.said.en.split(separator: " ")
                events.yield(.stageChanged(.processing))
                for n in 1...words.count {
                    try await Task.sleep(for: .milliseconds(80))
                    events.yield(.partial(words.prefix(n).joined(separator: " ")))
                }
                events.yield(.final(Transcript(text: Demo.said.en, confidence: 0.95, source: .cloud)))
                events.finish()
            }
            events.onTermination = { _ in task.cancel() }
        }
    }
}

struct DemoTranslator: Translator {
    var supportedLanguages: [Language] { get async { ["en", "es", "fr", "pt", "yo"].map { Language($0) } } }
    func isReady(source: Language, target: Language) async -> Bool { true }
    func prepare(source: Language, target: Language) async throws(TranslationError) {}
    func translate(_ text: String, source: Language, target: Language) async throws(TranslationError) -> String {
        try? await Task.sleep(for: .milliseconds(500))
        return Demo.said.es
    }
}

struct DemoSynthesizer: SpeechSynthesizer {
    func speak(_ text: String, language: Language, onStart: @escaping @Sendable (SpeechVoice) -> Void) async throws(SpeechError) {
        try? await Task.sleep(for: .milliseconds(900))
        onStart(.own)
        try? await Task.sleep(for: .seconds(Demo.shot == "face" ? 60 : 4))
    }
    func stop() async {}
}
