/// Speaks with `preferred` when it can, and with `fallback` when it cannot, so the translation is always heard. In
/// the app: the user's own voice through the server, or the phone's voice when no voice is recorded, there is no
/// network, the server fails, or the minutes of the user's voice their plan allows are used.
struct FallbackSpeechSynthesizer: SpeechSynthesizer {
    let preferred: any SpeechSynthesizer
    let fallback: any SpeechSynthesizer

    func speak(_ text: String, language: Language, onStart: @escaping @Sendable (SpeechVoice) -> Void) async throws(SpeechError) {
        do {
            try await preferred.speak(text, language: language, onStart: onStart)
        } catch {
            // When the user's own voice was refused for want of minutes, the phone's voice says so as it starts, so
            // the screen can tell them why.
            let allowanceUsed = error.allowanceUsed
            try await fallback.speak(text, language: language) { voice in
                if let allowanceUsed, voice == .phone {
                    onStart(.phoneAllowanceUsed(allowanceUsed))
                } else {
                    onStart(voice)
                }
            }
        }
    }

    func stop() async {
        await preferred.stop()
        await fallback.stop()
    }
}
