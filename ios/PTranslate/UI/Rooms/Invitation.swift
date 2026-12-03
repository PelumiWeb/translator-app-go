import Foundation

// Inviting someone to talk, in their language (ADR 0038). The links are the website's, so they open in any chat app
// and on a phone without Shinar: there, a page in the listener's language says how to get the app. Where the app is
// installed, Universal Links open it on Add <ID> instead.

/// The link in a person's QR code: the website's /add/<ID>. A phone without the app shows the invitation in its own
/// language.
func addLink(_ handle: String) -> URL {
    Brand.website.appending(path: "add").appending(path: handle)
}

/// An invitation, for someone who speaks `language`: the website's /i/<language>/<ID>, its page in that language.
func inviteLink(_ handle: String, in language: Language) -> URL {
    Brand.website.appending(path: "i").appending(path: language.tag).appending(path: handle)
}

/// What goes with the link, written in the listener's language from the app's own translations, whatever the
/// language of this phone.
func inviteMessage(from name: String, handle: String, in language: Language) -> String {
    String(
        localized: "Hi, it's \(name). Let's talk on \(Brand.name): you speak your language, I speak mine, and what I say reaches you in yours, in my own voice. Get the app and add me: @\(handle)",
        bundle: language.appWords
    )
}

/// The app's own link, which Info.plist registers: in QR codes and links shared before invitations were the website's,
/// and the invitation page's Open button.
private let appScheme = "shinar"

/// The ID in a scanned code or an opened link: the website's /i/<language>/<ID> or /add/<ID>, or shinar://add/<ID>.
/// Anything else is not ours.
func handle(fromCode raw: String) -> String? {
    guard let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
    let path = url.pathComponents.filter { $0 != "/" }
    let id: String?
    switch url.scheme?.lowercased() {
    case appScheme:
        id = url.host()?.lowercased() == "add" && path.count == 1 ? path[0] : nil
    case "https" where url.host()?.lowercased() == Brand.website.host()?.lowercased():
        switch (path.first, path.count) {
        case ("add", 2): id = path[1]
        case ("i", 3): id = path[2]
        default: id = nil
        }
    default:
        id = nil
    }
    guard let id = id?.lowercased(), !id.isEmpty else { return nil }
    return id
}

extension Language {
    /// The languages the app has its own words in, and so an invitation can be written in: its translations, each by
    /// its own name.
    static let withAppWords: [Language] = Bundle.main.localizations
        .filter { $0 != "Base" }
        .map { Language($0 == "zh-Hans" ? "zh" : $0) }
        .sorted { $0.ownName.localizedStandardCompare($1.ownName) == .orderedAscending }

    /// The app's own words in this language, whatever the phone's: for words written for someone else. Chinese is in
    /// simplified characters, as the app is.
    var appWords: Bundle? {
        Bundle.main.path(forResource: tag == "zh" ? "zh-Hans" : tag, ofType: "lproj").flatMap(Bundle.init(path:))
    }
}
