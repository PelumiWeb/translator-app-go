import SwiftUI
import UIKit

/// The "Glaze" palette (docs/design/glaze): cobalt glaze, gold and white, after the glazed brick of the plain of
/// Shinar. Light and dark, following the phone. No component writes a colour of its own: every colour on screen is one
/// of these.
///
/// Gold is a fill, never text on white, where it fails contrast; text on gold is `onGold` in both modes.
enum Palette {
    /// The screen.
    static let ground = dynamic(light: 0xFFFFFF, dark: 0x0B1633)
    /// Their messages, cards, grouped rows, an unread chat.
    static let surface = dynamic(light: 0xEEF2FA, dark: 0x15244A)
    /// A pale avatar tile, a pressed row.
    static let surfaceStrong = dynamic(light: 0xDCE5F6, dark: 0x22335F)
    /// Borders of fields and tiles.
    static let line = dynamic(light: 0xCCD6EA, dark: 0x2A3B66)
    /// Dividers.
    static let lineSoft = dynamic(light: 0xDCE3F0, dark: 0x22335F)
    /// What is typed into: the ground in light, a surface in dark.
    static let field = dynamic(light: 0xFFFFFF, dark: 0x15244A)

    /// The header slab, primary buttons, the record brick.
    static let glaze = fixed(0x1A4BB0)
    /// The user's own messages.
    static let bubbleMine = dynamic(light: 0x1A4BB0, dark: 0x2A5FD0)
    static let onGlaze = fixed(0xFFFFFF)
    static let onGlaze2 = fixed(0xDCE5F6)
    /// A tile set on the slab, as the avatar over a conversation: white by day, pale blue at night.
    static let slabTile = dynamic(light: 0xFFFFFF, dark: 0xDCE5F6)

    /// Text.
    static let ink = dynamic(light: 0x0D2A6B, dark: 0xF3F6FD)
    /// Secondary text, timestamps.
    static let ink2 = dynamic(light: 0x4A5878, dark: 0xA9B7D6)
    /// Words not yet spoken, placeholders.
    static let inkMuted = dynamic(light: 0x5A6989, dark: 0x8C9BC0)
    /// Text buttons.
    static let link = dynamic(light: 0x1A4BB0, dark: 0x8FB0FF)

    /// Voice and light: played bricks, the word being spoken, live dots, the other person's half face to face.
    static let gold = fixed(0xF2B23A)
    /// Text and glyphs on gold: the light mode's ink, in both modes.
    static let onGold = fixed(0x0D2A6B)
    /// A language chip on white.
    static let goldSoft = dynamic(light: 0xFCEBC4, dark: 0x3A3318)
    /// Bricks not yet played.
    static let brickIdle = dynamic(light: 0xC3CFE6, dark: 0x33457A)

    /// The mark's two voices on the screen's ground: cobalt over ink by day, gold over pale gold at night. On glaze
    /// they are `gold` over `onGlaze` instead.
    static let markFirst = dynamic(light: 0x1A4BB0, dark: 0xF2B23A)
    static let markSecond = dynamic(light: 0x0D2A6B, dark: 0xFCE7B5)

    /// A note's play brick: ink with a gold glyph by day, gold with a dark glyph at night.
    static let playBrick = dynamic(light: 0x0D2A6B, dark: 0xF2B23A)
    static let onPlayBrick = dynamic(light: 0xF2B23A, dark: 0x0B1633)

    /// A voice that is ready.
    static let success = dynamic(light: 0x187A50, dark: 0x5CCB94)
    static let successSoft = dynamic(light: 0xE3F3EA, dark: 0x123326)
    /// For destructive actions only ("Delete my voice"). Never for errors.
    static let danger = dynamic(light: 0xB23015, dark: 0xFF8A70)
    static let dangerSoft = dynamic(light: 0xFCE9E5, dark: 0x3A1A14)

    private static func fixed(_ hex: UInt32) -> Color {
        Color(uiColor: UIColor(hex: hex))
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        let light = UIColor(hex: light)
        let dark = UIColor(hex: dark)
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
