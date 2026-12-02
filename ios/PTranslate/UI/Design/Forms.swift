import SwiftUI

/// The design's text field: white by day and a surface at night, outlined, in the glaze colour while it has focus.
/// `prefix` is shown muted before the text, as the "@" of an ID.
struct GlazeTextField<Trailing: View>: View {
    let label: LocalizedStringKey
    @Binding var text: String
    var placeholder: LocalizedStringKey = ""
    var prefix: String?
    var compact = false
    var systemImage: String?
    @ViewBuilder var trailing: Trailing

    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 0) {
            if let systemImage {
                Image(systemName: systemImage).foregroundStyle(Palette.ink2).padding(.trailing, 10)
            }
            if let prefix {
                Text(verbatim: prefix).foregroundStyle(Palette.inkMuted)
            }
            TextField(label, text: $text, prompt: Text(placeholder).foregroundStyle(Palette.inkMuted))
                .focused($focused)
                .foregroundStyle(Palette.ink)
                .tint(Palette.glaze)
            trailing
        }
        .textRole(.body)
        .padding(.horizontal, 16)
        .frame(minHeight: compact ? 46 : 54)
        .background(Palette.field, in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(focused && !compact ? Palette.glaze : Palette.line, lineWidth: focused && !compact ? 2 : 1.5)
        }
        .accessibilityLabel(Text(label))
    }
}

extension GlazeTextField where Trailing == EmptyView {
    init(label: LocalizedStringKey, text: Binding<String>, placeholder: LocalizedStringKey = "", prefix: String? = nil, compact: Bool = false, systemImage: String? = nil) {
        self.init(label: label, text: text, placeholder: placeholder, prefix: prefix, compact: compact, systemImage: systemImage) { EmptyView() }
    }
}

/// The top of an onboarding step: back, then a brick for each of the `total` steps with the first `step` laid, then
/// "2 of 5".
struct OnboardingHeader: View {
    let step: Int
    let total: Int
    let onBack: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                if let onBack {
                    BackButton(action: onBack)
                }
                HStack(spacing: 4) {
                    ForEach(0..<total, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 2).fill(index < step ? Palette.glaze : Palette.brickIdle).frame(height: 7)
                    }
                }
            }
            Text("\(step) of \(total)").textRole(.captionStrong).foregroundStyle(Palette.ink2)
        }
        .accessibilityElement(children: .contain)
    }
}

/// Back, as a chevron in a 44-point target, for screens without a navigation bar.
struct BackButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back")
    }
}

/// A suggested value to pick, as the free IDs offered when one is taken.
struct SuggestionChip: View {
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(verbatim: text).textRole(.previewStrong).foregroundStyle(Palette.ink)
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(Palette.goldSoft, in: RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
    }
}

// The design's three forms of notice. None is red, and none blames the person: each says what happened and what to
// do next.

/// For a problem that fixes itself: a brick at the top with a spinner.
struct Toast: View {
    let text: LocalizedStringKey

    var body: some View {
        HStack(spacing: 10) {
            ProgressView().tint(Palette.ink2).controlSize(.small)
            Text(text).textRole(.preview).foregroundStyle(Palette.ink)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.line))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// For something the person must do: an icon, a title, a line, and the action.
struct Banner: View {
    let systemImage: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    let action: LocalizedStringKey
    let onAction: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: systemImage).font(.system(size: 20)).foregroundStyle(Palette.glaze)
                    .frame(width: 32, height: 32)
                    .background(Palette.surfaceStrong, in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).textRole(.bodyStrong).foregroundStyle(Palette.ink)
                    Text(message).textRole(.preview).foregroundStyle(Palette.ink2)
                }
                Spacer(minLength: 0)
            }
            Button(action, action: onAction).buttonStyle(PrimaryButtonStyle())
        }
        .padding(16)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
    }
}

/// For a recording that did not work: a line above the mic, with what to try. The text comes already in the person's
/// language.
struct Hint: View {
    let text: String
    var systemImage = "arrow.counterclockwise"

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage).foregroundStyle(Palette.ink2)
            Text(text).textRole(.preview).foregroundStyle(Palette.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}
