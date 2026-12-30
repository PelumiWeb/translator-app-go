import Foundation

/// Brings the user's voice back from the server to a phone that has no copy of it: after signing in again, on a new
/// phone, or when an earlier try was cut off. The interpreter speaks in the user's voice only when the phone has it,
/// so a fetch that fails must not be the last one: this is asked at every launch and sign-in, and again before
/// speaking.
@MainActor
final class KeptVoiceRestorer {
    private let account: Account
    private let voice: any VoiceSampleStore

    /// The fetch in progress, which everyone who asks meanwhile waits for, and whose it is.
    private var fetching: (token: String, task: Task<Bool, Never>)?
    /// The session the server said has no voice, so it is not asked before every sentence.
    private var withoutVoice: String?

    init(account: Account, voice: any VoiceSampleStore) {
        self.account = account
        self.voice = voice
    }

    /// Makes sure the phone has the user's voice, fetching it if it must. False when there is none, or it could not be
    /// fetched just now.
    @discardableResult
    func restore() async -> Bool {
        if voice.state.duration != nil { return true }
        guard let token = account.token, token != withoutVoice else { return false }
        if let fetching, fetching.token == token { return await fetching.task.value }

        // A task of its own, so that a screen that goes away, or speech that is stopped, does not cut it off.
        let task = Task { await fetch(token: token) }
        fetching = (token, task)
        let restored = await task.value
        if fetching?.task == task { fetching = nil }
        return restored
    }

    private func fetch(token: String) async -> Bool {
        do {
            guard try await account.keptVoice() != nil else {
                withoutVoice = token
                return false
            }
            let audio = try PCMAudio(wav: try await account.keptVoiceAudio())
            // Signed out meanwhile: the next person must not speak in this voice. Recorded meanwhile: that one stays.
            guard account.token == token else { return false }
            if voice.state.duration == nil { try await voice.save(audio) }
            return true
        } catch {
            return false // asked again before the next sentence is spoken
        }
    }
}
