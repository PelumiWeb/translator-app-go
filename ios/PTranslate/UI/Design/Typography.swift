import SwiftUI
import UIKit

/// Glaze's type scale. Funnel Display for titles, names and big spoken lines; Funnel Sans for the rest. Both are bundled
/// (SIL Open Font License, Resources/Fonts) and cover Latin only: Arabic, Cyrillic, Hindi, Korean and the other
/// scripts, and Latin letters outside Funnel such as Yoruba's and Vietnamese's, fall back to the system font.
///
/// Every role grows with Dynamic Type relative to a system style. Display roles stop at about 1.4 times their size, so
/// a title still fits a phone; nothing turns scaling off.
enum TextRole {
    /// A screen's title, as "Chats": 34/40.
    case title
    /// A person's name over a conversation: 30/34.
    case name
    /// A section's title: 22/28.
    case section
    /// A smaller section's title: 20/26.
    case sectionSmall
    /// What is being written down as the person speaks: 32/40.
    case liveTranscript
    /// A line spoken face to face: 30/36.
    case faceLine
    /// The recording timer: 56/60, with tabular figures.
    case timer
    /// The words of a voice note, as they are heard: 21/29.
    case transcript
    /// Text messages, rows, buttons: 17/23.
    case body
    case bodyMedium
    case bodyStrong
    /// A one-line preview, a lead under a title: 15/20.
    case preview
    case previewStrong
    /// The original words of a message, in italic: 15/21.
    case original
    /// A language chip: 14.
    case chip
    /// Times, statuses, small print: 13/18.
    case caption
    case captionStrong
    /// The line under a message: 12/16.
    case micro

    private enum Face: String {
        case displayMedium = "FunnelDisplay-Medium"
        case displayBold = "FunnelDisplay-Bold"
        case regular = "FunnelSans-Regular"
        case medium = "FunnelSans-Medium"
        case semibold = "FunnelSans-SemiBold"
        case italic = "FunnelSans-Italic"
    }

    private var spec: (face: Face, size: CGFloat, lineHeight: CGFloat, tracking: CGFloat, style: Font.TextStyle) {
        switch self {
        case .title: (.displayBold, 34, 40, -0.6, .largeTitle)
        case .name: (.displayBold, 30, 34, -0.5, .largeTitle)
        case .section: (.displayBold, 22, 28, -0.2, .title2)
        case .sectionSmall: (.displayBold, 20, 26, -0.2, .title3)
        case .liveTranscript: (.displayMedium, 32, 40, -0.4, .title)
        case .faceLine: (.displayMedium, 30, 36, -0.4, .title)
        case .timer: (.displayMedium, 56, 60, -1, .largeTitle)
        case .transcript: (.medium, 21, 29, 0, .title3)
        case .body: (.regular, 17, 23, 0, .body)
        case .bodyMedium: (.medium, 17, 23, 0, .body)
        case .bodyStrong: (.semibold, 17, 22, 0, .headline)
        case .preview: (.regular, 15, 20, 0, .subheadline)
        case .previewStrong: (.semibold, 15, 20, 0, .subheadline)
        case .original: (.italic, 15, 21, 0, .subheadline)
        case .chip: (.semibold, 14, 18, 0, .subheadline)
        case .caption: (.regular, 13, 18, 0, .footnote)
        case .captionStrong: (.semibold, 13, 18, 0, .footnote)
        case .micro: (.regular, 12, 16, 0, .caption)
        }
    }

    var font: Font {
        let spec = spec
        let font = Font.custom(spec.face.rawValue, size: spec.size, relativeTo: spec.style)
        return self == .timer ? font.monospacedDigit() : font
    }

    fileprivate var tracking: CGFloat { spec.tracking }
    fileprivate var style: Font.TextStyle { spec.style }
    fileprivate var isDisplay: Bool { spec.face == .displayBold || spec.face == .displayMedium }

    /// The space between lines that brings the font's own line height to the design's.
    fileprivate var extraLeading: CGFloat {
        let spec = spec
        let natural = UIFont(name: spec.face.rawValue, size: spec.size)?.lineHeight ?? spec.size * 1.25
        return max(spec.lineHeight - natural, 0)
    }
}

extension Font {
    /// Funnel Display at a size of its own, as for an avatar's initial.
    static func display(_ size: CGFloat, relativeTo style: TextStyle = .title2) -> Font {
        .custom("FunnelDisplay-Bold", size: size, relativeTo: style)
    }

    /// Funnel Sans SemiBold at a size of its own, as for a button's glyph label.
    static func sansSemibold(_ size: CGFloat, relativeTo style: TextStyle = .body) -> Font {
        .custom("FunnelSans-SemiBold", size: size, relativeTo: style)
    }
}

extension View {
    /// Sets the font, line spacing and tracking of a role of the type scale.
    func textRole(_ role: TextRole) -> some View {
        modifier(TextRoleStyle(role: role))
    }
}

private struct TextRoleStyle: ViewModifier {
    let role: TextRole
    @ScaledMetric private var leading: CGFloat

    init(role: TextRole) {
        self.role = role
        _leading = ScaledMetric(wrappedValue: role.extraLeading, relativeTo: role.style)
    }

    func body(content: Content) -> some View {
        content
            .font(role.font)
            .lineSpacing(leading)
            .tracking(role.tracking)
            // accessibility1 is about 1.3 to 1.4 times the default size for the display styles.
            .dynamicTypeSize(role.isDisplay ? ...DynamicTypeSize.accessibility1 : ...DynamicTypeSize.accessibility5)
    }
}
