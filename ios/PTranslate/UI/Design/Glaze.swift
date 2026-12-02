import SwiftUI

// The pieces every Glaze screen is built from: the slab at the top, language chips, avatar tiles, the shape of a
// message, and grouped cards.

/// The glaze slab at the top of a screen, running up under the status bar, its bottom corners rounded.
struct HeaderSlab<Content: View>: View {
    var spacing: CGFloat = 12
    var bottom: CGFloat = 20
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, bottom)
        .foregroundStyle(Palette.onGlaze)
        .background {
            UnevenRoundedRectangle(bottomLeadingRadius: 30, bottomTrailingRadius: 30)
                .fill(Palette.glaze)
                .ignoresSafeArea(edges: .top)
        }
    }
}

/// A square button on the slab, as Close.
struct SlabButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Palette.onGlaze)
                .frame(width: 44, height: 44)
                .background(Palette.onGlaze.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The search field on the slab.
struct SlabSearchField: View {
    let prompt: LocalizedStringKey
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.onGlaze)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Palette.onGlaze2))
                .textRole(.body)
                .foregroundStyle(Palette.onGlaze)
                .tint(Palette.gold)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.onGlaze2)
                        .frame(width: 32, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(Palette.onGlaze.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// A small label in a brick, as a language's name.
struct Chip: View {
    let text: String
    var fill: Color = Palette.goldSoft
    var foreground: Color = Palette.ink

    var body: some View {
        Text(verbatim: text)
            .textRole(.chip)
            .foregroundStyle(foreground)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 10)
            .frame(minHeight: 28)
            .background(fill, in: RoundedRectangle(cornerRadius: 7))
    }
}

/// Who speaks what, on the slab: their language in its own name on gold, a two-way arrow, the user's on white.
struct LanguagePair: View {
    let theirs: Language
    let yours: Language

    var body: some View {
        // Side by side, or one under the other when large text leaves no room.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { chips }
            VStack(alignment: .leading, spacing: 6) { chips }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Speaks \(theirs.localName). You hear \(yours.localName).")
    }

    @ViewBuilder
    private var chips: some View {
        Chip(text: theirs.ownName, fill: Palette.gold, foreground: Palette.onGold)
            .environment(\.locale, Locale(identifier: theirs.tag))
        Image(systemName: "arrow.left.arrow.right")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Palette.onGlaze)
        Chip(text: yours.ownName, fill: Palette.onGlaze, foreground: Palette.glaze)
    }
}

/// A person's initial in a brick. Each person keeps the same colour, picked from their name.
struct AvatarTile: View {
    enum Style { case byName, onSlab, mine }

    let name: String
    var size: CGFloat = 52
    var style = Style.byName

    var body: some View {
        let (fill, foreground) = colours
        Text(verbatim: name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "?")
            .font(.display(size * 0.42))
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(foreground)
            .frame(width: size, height: size)
            .background(fill, in: RoundedRectangle(cornerRadius: size * 0.27))
            .accessibilityHidden(true)
    }

    private var colours: (Color, Color) {
        switch style {
        case .onSlab: return (Palette.slabTile, Palette.glaze)
        case .mine: return (Palette.glaze, Palette.onGlaze)
        case .byName:
            let pick = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 9973 } % 3
            return [(Palette.glaze, Palette.onGlaze), (Palette.gold, Palette.onGold), (Palette.surfaceStrong, Palette.ink)][pick]
        }
    }
}

extension Shape where Self == UnevenRoundedRectangle {
    /// A message: rounded but for the corner nearest its sender, at the bottom.
    static func message(mine: Bool) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 16,
            bottomLeadingRadius: mine ? 16 : 4,
            bottomTrailingRadius: mine ? 4 : 16,
            topTrailingRadius: 16
        )
    }
}

/// Rows grouped on a surface card, as in a settings list.
struct GroupedCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
    }
}

/// The line between two rows of a grouped card.
struct CardDivider: View {
    var body: some View {
        Rectangle().fill(Palette.lineSoft).frame(height: 1).padding(.leading, 16)
    }
}

/// One row of a grouped card: a title, an optional value, and a chevron when it leads somewhere.
struct CardRow: View {
    let title: LocalizedStringKey
    var value: String?
    var detail: String?
    var chevron = true
    var tint = Palette.ink

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).textRole(.body).foregroundStyle(tint)
                if let detail {
                    Text(verbatim: detail).textRole(.caption).foregroundStyle(Palette.ink2)
                }
            }
            Spacer(minLength: 8)
            if let value {
                Text(verbatim: value).textRole(.body).foregroundStyle(Palette.ink2).lineLimit(1)
            }
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.ink2)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

/// The small title over a group of rows.
struct GroupTitle: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .textRole(.previewStrong)
            .foregroundStyle(Palette.ink2)
            .padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
    }
}
