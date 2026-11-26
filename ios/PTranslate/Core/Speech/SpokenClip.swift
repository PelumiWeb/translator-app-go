import Foundation
import Observation

/// The last translation the interpreter spoke in the user's own voice, kept so they can share it. Only their own
/// voice is kept: speech in the phone's voice never is.
@MainActor
@Observable
final class SpokenClip {
    private(set) var audio: PCMAudio?
    /// The language `audio` speaks.
    private(set) var language: Language?

    func keep(_ audio: PCMAudio, language: Language) {
        self.audio = audio
        self.language = language
    }

    func clear() {
        audio = nil
        language = nil
    }
}
