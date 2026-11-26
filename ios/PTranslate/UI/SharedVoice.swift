import SwiftUI
import UniformTypeIdentifiers

/// The user's own voice, to share out of the app as an M4A audio file. The file is made only when the share sheet
/// asks for it, so opening the menu fetches nothing. WhatsApp shows it as an audio file, not as one of its own voice
/// notes. Only the user's own voice is ever offered: other people's stays in the app.
struct SharedVoice: Transferable, Sendable {
    /// The language the voice speaks, for the file's name and the share sheet's title.
    let language: Language
    let audio: @Sendable () async throws -> PCMAudio

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .mpeg4Audio) { voice in
            SentTransferredFile(try await voice.audio().m4aFile(named: "\(Brand.name) (\(voice.language.localName))"))
        }
    }
}

/// The share button for the user's own voice, as the share sheet's title and the menu's line say it.
struct ShareVoiceLink: View {
    let voice: SharedVoice

    var body: some View {
        ShareLink(item: voice, preview: SharePreview(Text("Your voice in \(voice.language.localName)"))) {
            Label("Share in your voice", systemImage: "square.and.arrow.up")
        }
    }
}
