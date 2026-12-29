import UIKit

/// Sharing the user's own voice out of the app: as a listening link (ADR 0042), or as an M4A audio file. The file is made first and the share sheet
/// is given the finished file: WhatsApp, among others, refuses an item the sheet only promises to make later. It
/// shows the file as audio, not as one of its own voice notes. Only the user's own voice is ever offered: other
/// people's stays in the app.
enum VoiceSharing {
    /// The file's name, which the receiving app may show: the app and the language the voice speaks.
    static func fileName(_ language: Language) -> String {
        "\(Brand.name) (\(language.localName))"
    }

    @MainActor
    static func present(_ file: URL) {
        present(items: [file])
    }

    /// A listening link, with the message that goes before it.
    @MainActor
    static func present(message: String, link: URL) {
        present(items: [message, link])
    }

    /// Shows the system share sheet for `items` over whatever is on screen.
    @MainActor
    private static func present(items: [Any]) {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
            var top = scene.keyWindow?.rootViewController
        else { return }
        while let presented = top.presentedViewController {
            top = presented
        }
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = top.view
        top.present(sheet, animated: true)
    }
}
