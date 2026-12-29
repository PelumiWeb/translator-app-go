import Foundation

/// Says text aloud. The app depends on this protocol only: today the phone's built-in voices are behind it, later
/// a voice cloned from the speaker.
protocol SpeechSynthesizer: Sendable {
    /// Speaks `text` in `language` and returns when it has finished, or when `stop()` cut it short. Cancelling the
    /// caller stops it too, as far as each implementation can. Fails if it cannot be spoken, for example because
    /// the phone has no voice for that language.
    ///
    /// `onStart` is called once, when the speech becomes audible, with the voice it is in. That can be seconds after
    /// the call: a voice made on the server takes that long. It may be called on another thread.
    func speak(_ text: String, language: Language, onStart: @escaping @Sendable (SpeechVoice) -> Void) async throws(SpeechError)

    /// Stops whatever is being spoken. Does nothing if nothing is. Async, unlike Android's, because a voice may be
    /// playing on the main actor, which another thread can reach only by waiting for it.
    func stop() async
}

extension SpeechSynthesizer {
    func speak(_ text: String, language: Language) async throws(SpeechError) {
        try await speak(text, language: language, onStart: { _ in })
    }
}

/// Whose voice a translation is spoken in.
enum SpeechVoice: Equatable, Sendable {
    /// The user's own, made on the server from their recording.
    case own

    /// One of the phone's built-in voices.
    case phone

    /// One of the phone's built-in voices, because the user has used the minutes of their own voice that this allows.
    case phoneAllowanceUsed(VoiceAllowance)
}

/// What limits the minutes in the user's own voice: the free trial, the subscription's month, or any 24 hours.
enum VoiceAllowance: Equatable, Sendable {
    case trial, month, day

    /// From the server's refusal; nil when it refused for another reason.
    init?(refusal code: String?) {
        switch code {
        case "trial_limit_reached": self = .trial
        case "monthly_limit_reached": self = .month
        case "voice_limit_reached": self = .day
        default: return nil
        }
    }
}

/// Why something could not be spoken, in words for the user.
struct SpeechError: LocalizedError, Equatable {
    let message: String

    /// The user's own voice was refused because they have used the minutes of it that this allows.
    var allowanceUsed: VoiceAllowance?

    var errorDescription: String? { message }
}
