import SwiftUI

/// The main action of a screen: a glaze brick with white words.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textRole(.bodyStrong)
            .foregroundStyle(Palette.onGlaze)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 20)
            .background(Palette.glaze.opacity(isEnabled ? 1 : 0.35), in: RoundedRectangle(cornerRadius: 14))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// The second action beside a primary one: outlined, in the link colour.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textRole(.bodyStrong)
            .foregroundStyle(isEnabled ? Palette.link : Palette.inkMuted)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 20)
            .background(configuration.isPressed ? Palette.surfaceStrong : Palette.field, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.line, lineWidth: 1.5))
            .contentShape(RoundedRectangle(cornerRadius: 14))
    }
}

/// A small gold action inside a card, as "Add".
struct GoldButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textRole(.bodyStrong)
            .foregroundStyle(Palette.onGold)
            .frame(minWidth: 44, minHeight: 44)
            .padding(.horizontal, 20)
            .background(Palette.gold.opacity(isEnabled ? 1 : 0.5), in: RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// Deleting something the person made, as their voice: soft red, never an alarm.
struct DangerButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textRole(.bodyStrong)
            .foregroundStyle(Palette.danger)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(Palette.dangerSoft, in: RoundedRectangle(cornerRadius: 14))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension View {
    /// Liquid Glass came with iOS 26; before that, the plain bordered button, the nearest look iOS 18 has.
    @ViewBuilder
    func glassButtonStyle() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glass)
        } else {
            buttonStyle(.bordered)
        }
    }
}

/// A quiet action: words in the link colour, as "Show original" or "Not now, use the phone's voice".
struct TextButton: View {
    let title: LocalizedStringKey
    var role: TextRole = .previewStrong
    let action: () -> Void

    init(_ title: LocalizedStringKey, role: TextRole = .previewStrong, action: @escaping () -> Void) {
        self.title = title
        self.role = role
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .textRole(role)
                .foregroundStyle(Palette.link)
                .multilineTextAlignment(.center)
                .frame(minHeight: 44)
                .padding(.horizontal, 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Something the person should know, never styled as an alarm: an outline icon and the words. The text comes already in
/// the person's language, from where the problem was put in words.
struct Notice: View {
    let text: String

    var body: some View {
        Label {
            Text(text).textRole(.preview).foregroundStyle(Palette.ink)
        } icon: {
            Image(systemName: "info.circle").foregroundStyle(Palette.ink2)
        }
    }
}

extension Language {
    /// The language's name in itself, as the design asks: "Español", not "Spanish".
    var ownName: String {
        let locale = Locale(identifier: tag)
        guard let name = locale.localizedString(forLanguageCode: tag) else { return tag }
        return name.prefix(1).uppercased(with: locale) + name.dropFirst()
    }

    /// The language's name in the phone's language, to help find it in a list.
    var localName: String {
        guard let name = Locale.current.localizedString(forLanguageCode: tag) else { return tag }
        return name.prefix(1).uppercased() + name.dropFirst()
    }
}

/// "0:07", for timers; the fonts' tabular figures keep it from jittering.
func clock(_ duration: Duration) -> String {
    let seconds = Int(duration.components.seconds)
    return "\(seconds / 60):" + String(format: "%02d", seconds % 60)
}
