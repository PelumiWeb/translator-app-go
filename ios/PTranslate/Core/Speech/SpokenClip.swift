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
    /// The server's job that made it, which a listening link is made from.
    private(set) var jobID: String?
    /// The listening link already made of it, so that sharing it twice makes one.
    var link: ListeningLink?

    func keep(_ audio: PCMAudio, language: Language, jobID: String) {
        self.audio = audio
        self.language = language
        self.jobID = jobID
        link = nil
    }

    func clear() {
        audio = nil
        language = nil
        jobID = nil
        link = nil
    }

    /// The link was stopped: the next one shared is a new one.
    func linkStopped(id: ListeningLink.ID) {
        if link?.id == id { link = nil }
    }
}
