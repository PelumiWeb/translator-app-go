import SwiftUI

/// The words of a message lighting up as they are heard: those already spoken in ink, the rest muted, and the word
/// being spoken underlined in gold. Each word takes 250 ms to light, or no time with Reduce Motion. When nothing plays,
/// every word is lit.
///
/// No word timings reach the phone: the server sends the speech alone. So the words follow the clock from when the clip
/// started, each word taking its share of the clip by its length in characters (`spokenWord`).
struct LitTranscript: View {
    let text: String
    let playing: Bool
    /// The clip's length once it starts; nil before.
    let length: Duration?
    var role = TextRole.transcript

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var started: Date?

    var body: some View {
        let words = text.split(separator: " ").map(String.init)
        TimelineView(.animation(paused: !playing || started == nil)) { context in
            let current: Int? = {
                guard playing, let started, let length else { return nil }
                let progress = context.date.timeIntervalSince(started) / max(length / .seconds(1), 0.1)
                return spokenWord(at: progress, in: words)
            }()
            Self.tagged(words)
                .textRole(role)
            // Drawn white so the renderer can tint each word to exactly its colour.
            .foregroundStyle(.white)
            .textRenderer(LitWords(lit: Double(current ?? words.count), current: current ?? -1))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: current)
        }
        .onChange(of: length, initial: true) { _, length in started = length == nil ? nil : .now }
        .onChange(of: playing) { _, playing in if !playing { started = nil } }
    }

    /// The words as one text, each tagged with its place so the renderer can find it.
    private static func tagged(_ words: [String]) -> Text {
        var text = Text(verbatim: "")
        for (index, word) in words.enumerated() {
            let tagged: Text = Text(verbatim: word).customAttribute(WordIndex(index))
            text = Text("\(text)\(tagged)")
            if index + 1 < words.count { text = Text("\(text)\(Text(verbatim: " "))") }
        }
        return text
    }
}

/// Which word is being spoken `progress` (0 to 1) of the way through a clip, each word taking a share of the clip by
/// its length in characters.
func spokenWord(at progress: Double, in words: [String]) -> Int {
    let total = words.reduce(0) { $0 + $1.count }
    guard total > 0 else { return 0 }
    let reached = min(max(progress, 0), 1) * Double(total)
    var end = 0
    for (index, word) in words.enumerated() {
        end += word.count
        if Double(end) > reached { return index }
    }
    return words.count - 1
}

private struct WordIndex: TextAttribute {
    let index: Int
    init(_ index: Int) { self.index = index }
}

/// Tints each word between muted and ink by how far `lit` has reached it, and underlines the `current` word. `lit`
/// animates, so a word fades into ink rather than switching.
private struct LitWords: TextRenderer, Animatable {
    var lit: Double
    let current: Int

    var animatableData: Double {
        get { lit }
        set { lit = newValue }
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let ink = Palette.ink.resolve(in: context.environment)
        let muted = Palette.inkMuted.resolve(in: context.environment)
        for line in layout {
            for run in line {
                guard let word = run[WordIndex.self] else {
                    context.draw(run)
                    continue
                }
                let share = Float(min(max(lit - Double(word.index) + 1, 0), 1))
                if word.index == current {
                    let bounds = run.typographicBounds.rect
                    context.fill(
                        Path(CGRect(x: bounds.minX, y: bounds.maxY - 4, width: bounds.width, height: 4)),
                        with: .color(Palette.gold)
                    )
                }
                var tinted = context
                tinted.addFilter(.colorMultiply(Color(mix(muted, ink, share))))
                tinted.draw(run)
            }
        }
    }

    private func mix(_ from: Color.Resolved, _ to: Color.Resolved, _ share: Float) -> Color.Resolved {
        Color.Resolved(
            red: from.red + (to.red - from.red) * share,
            green: from.green + (to.green - from.green) * share,
            blue: from.blue + (to.blue - from.blue) * share,
            opacity: 1
        )
    }
}
