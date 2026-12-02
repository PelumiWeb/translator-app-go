import SwiftUI

/// What the record brick is doing.
enum RecordControlState: Equatable {
    /// Waiting: a microphone.
    case idle

    /// Listening: a stop square.
    case recording

    /// Writing down or translating: a spinner.
    case working

    /// Making the voice, 2 to 5 seconds: a speaker.
    case preparingVoice

    /// The translation can be heard: a speaker. The sound is the feedback.
    case speaking
}

/// The record brick: a rounded square that records, stops, and stops speech. On the ground it is glaze with a gold
/// glyph; on a glaze surface, `gold` makes it gold with a dark glyph. It does not loop: what moves while recording is
/// the level meter beside it, where there is one.
struct RecordControl: View {
    let state: RecordControlState
    /// What a tap does now, for VoiceOver ("Start recording").
    let label: LocalizedStringKey
    /// The state in words, for VoiceOver ("0:12").
    var value: String?
    var enabled = true
    var size: CGFloat = 84
    var gold = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            glyph
                .frame(width: size, height: size)
                .background(gold ? Palette.gold : Palette.glaze, in: RoundedRectangle(cornerRadius: size * 0.28))
                .shadow(color: Palette.onGold.opacity(gold ? 0 : 0.35), radius: 8, y: 6)
                .contentShape(RoundedRectangle(cornerRadius: size * 0.28))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
        .accessibilityLabel(Text(label))
        .accessibilityValue(value ?? "")
    }

    private var tint: Color { gold ? Palette.onGold : Palette.gold }

    @ViewBuilder
    private var glyph: some View {
        switch state {
        case .idle:
            Image(systemName: "mic.fill")
                .font(.system(size: size * 0.36, weight: .medium))
                .foregroundStyle(tint)
        case .recording:
            RoundedRectangle(cornerRadius: 4)
                .fill(tint)
                .frame(width: size * 0.27, height: size * 0.27)
        case .working:
            ProgressView()
                .tint(tint)
        case .preparingVoice, .speaking:
            Image(systemName: "speaker.wave.2.fill")
                .font(.system(size: size * 0.32, weight: .medium))
                .foregroundStyle(tint)
        }
    }
}
