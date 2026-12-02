import SwiftUI

/// The two languages face to face, in the pill on the seam between the halves: the listener's on soft gold, a swap
/// between, the speaker's on a surface. Each opens the list of languages.
struct LanguageChips: View {
    let source: Language
    let target: Language
    let enabled: Bool
    let swapEnabled: Bool
    let onSourceTapped: () -> Void
    let onTargetTapped: () -> Void
    let onSwapTapped: () -> Void

    var body: some View {
        // In a row, or one under the other when large text leaves no room.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) { chips }
            VStack(spacing: 4) { chips }
        }
        .padding(6)
        .background(Palette.field, in: RoundedRectangle(cornerRadius: 18))
        .shadow(color: Palette.onGold.opacity(0.35), radius: 12, y: 8)
        .disabled(!enabled)
    }

    @ViewBuilder
    private var chips: some View {
        chip(target.ownName, fill: Palette.goldSoft, text: Palette.ink, action: onTargetTapped)
            .environment(\.locale, Locale(identifier: target.tag))
            .accessibilityLabel("They hear \(target.localName)")
            .accessibilityHint("Changes the language they hear")
        Button(action: onSwapTapped) {
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .disabled(!enabled || !swapEnabled)
        .opacity(enabled && swapEnabled ? 1 : 0.4)
        .accessibilityLabel("Swap the languages")
        chip(source.ownName, fill: Palette.surface, text: Palette.link, action: onSourceTapped)
            .accessibilityLabel("You speak \(source.localName)")
            .accessibilityHint("Changes the language you speak")
    }

    private func chip(_ title: String, fill: Color, text: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .textRole(.previewStrong)
                .foregroundStyle(text)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(fill, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}

/// A searchable list of languages, in a sheet. Each shows its own name, and the phone's name for it.
struct LanguagePicker: View {
    let title: LocalizedStringKey
    let options: [Language]
    let selected: Language
    let onSelect: (Language) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var shown: [Language] {
        let sorted = options.sorted { $0.localName.localizedStandardCompare($1.localName) == .orderedAscending }
        guard !query.isEmpty else { return sorted }
        return sorted.filter { $0.ownName.localizedStandardContains(query) || $0.localName.localizedStandardContains(query) }
    }

    var body: some View {
        NavigationStack {
            List(shown, id: \.self) { language in
                Button {
                    onSelect(language)
                    dismiss()
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(language.ownName)
                                .textRole(.body)
                                .foregroundStyle(Palette.ink)
                            if language.localName != language.ownName {
                                Text(language.localName)
                                    .textRole(.caption)
                                    .foregroundStyle(Palette.ink2)
                            }
                        }
                        Spacer()
                        if language == selected {
                            Image(systemName: "checkmark")
                                .foregroundStyle(Palette.link)
                                .accessibilityLabel("Selected")
                        }
                    }
                    .contentShape(Rectangle())
                }
                .listRowBackground(Palette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(Palette.ground)
            .searchable(text: $query)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
