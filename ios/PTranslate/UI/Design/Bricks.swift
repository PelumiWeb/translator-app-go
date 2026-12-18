import SwiftUI

// Glaze draws sound as bricks, not bars: 7 by 5 points, 2 apart, one to five to a column.

/// A note's waveform in bricks: a column for each stretch of `levels`, one to five bricks high, the played part
/// (`played`, 0 to 1) in `lit` and the rest in `idle`. As many columns as fit.
struct BrickWaveform: View {
    let levels: [Float]
    var played: Double = 0
    var lit: Color = Palette.gold
    var idle: Color = Palette.brickIdle

    private static let brick = CGSize(width: 7, height: 5)
    private static let gap: CGFloat = 2

    var body: some View {
        Canvas { canvas, size in
            guard !levels.isEmpty else { return }
            let columns = max(Int((size.width + Self.gap) / (Self.brick.width + Self.gap)), 1)
            let litColumns = Int((Double(columns) * min(max(played, 0), 1)).rounded())
            for column in 0..<columns {
                // Each column takes the loudest of the levels it stands for.
                let from = column * levels.count / columns
                let to = max((column + 1) * levels.count / columns, from + 1)
                let level = levels[from..<min(to, levels.count)].max() ?? 0
                let count = 1 + Int((min(max(level, 0), 1) * 4).rounded())
                let x = CGFloat(column) * (Self.brick.width + Self.gap)
                for row in 0..<count {
                    let y = size.height - CGFloat(row + 1) * Self.brick.height - CGFloat(row) * Self.gap
                    canvas.fill(
                        Path(roundedRect: CGRect(origin: CGPoint(x: x, y: y), size: Self.brick), cornerRadius: 1.5),
                        with: .color(column < litColumns ? lit : idle)
                    )
                }
            }
        }
        .frame(height: 5 * Self.brick.height + 4 * Self.gap)
        .accessibilityHidden(true)
    }
}

/// Levels for a note whose own waveform does not reach the phone: varied, and the same each time for the same note.
func brickLevels(for id: String) -> [Float] {
    let seed = id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 9973 }
    return (0..<24).map { Float(0.1 + 0.9 * abs(sin(Double(seed % 97) + Double($0) * 1.7))) }
}

/// A note on its way, laid brick by brick: five steps, the first `done` in gold and the next one pulsing, once every
/// 1.2 seconds. With Reduce Motion it stands still.
struct BrickProgress: View {
    let done: Int
    var steps = 5
    /// The colour of a step not reached, on the bubble it sits in.
    var idle: Color = Palette.onGlaze.opacity(0.3)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = false

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<steps, id: \.self) { step in
                RoundedRectangle(cornerRadius: 2)
                    .fill(step <= done ? Palette.gold : idle)
                    .opacity(step == done ? (reduceMotion ? 0.65 : lit ? 1 : 0.3) : 1)
                    .frame(width: 12, height: 7)
            }
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { lit = true }
        }
        .accessibilityHidden(true)
    }
}

/// The note's thirty seconds as thirty bricks, one for each second recorded.
struct SecondBricks: View {
    let elapsed: Duration
    var limit = 30

    var body: some View {
        let seconds = Int(elapsed.components.seconds)
        HStack(spacing: 3) {
            ForEach(0..<limit, id: \.self) { second in
                RoundedRectangle(cornerRadius: 2)
                    .fill(second < seconds ? Palette.gold : Palette.onGlaze.opacity(0.2))
                    .frame(height: 10)
            }
        }
        .accessibilityHidden(true)
    }
}

/// How much of an allowance is used, as ten bricks: the used share in gold, the rest idle. Any use lights a brick, and
/// only all of it lights all ten.
struct UsageBricks: View {
    let fraction: Double

    static let count = 10

    var body: some View {
        let lit = Self.lit(fraction)
        HStack(spacing: 3) {
            ForEach(0..<Self.count, id: \.self) { brick in
                RoundedRectangle(cornerRadius: 2)
                    .fill(brick < lit ? Palette.gold : Palette.brickIdle)
                    .frame(height: 8)
            }
        }
        .accessibilityHidden(true)
    }

    static func lit(_ fraction: Double) -> Int {
        guard fraction > 0 else { return 0 }
        guard fraction < 1 else { return count }
        return min(max(Int((fraction * Double(count)).rounded()), 1), count - 1)
    }
}

/// The microphone's level as 24 columns of up to six bricks, raised from the bottom as the person speaks. `level` is
/// 0 to 1; each column takes its own share of it, so the meter has a shape rather than a flat top.
struct LevelBricks: View {
    let level: Float
    var columns = 24

    private static let weights: [Float] = (0..<24).map { 0.55 + 0.45 * Float(abs(sin(Double($0) * 2.3 + 0.7))) }

    var body: some View {
        Canvas { canvas, size in
            let brick = CGSize(width: 8, height: 6)
            let gap: CGFloat = 3
            let width = CGFloat(columns) * brick.width + CGFloat(columns - 1) * gap
            let left = (size.width - width) / 2
            for column in 0..<columns {
                let share = min(max(level, 0), 1) * Self.weights[column % Self.weights.count]
                let count = Int((share * 6).rounded())
                for row in 0..<count {
                    let origin = CGPoint(
                        x: left + CGFloat(column) * (brick.width + gap),
                        y: size.height - CGFloat(row + 1) * brick.height - CGFloat(row) * gap
                    )
                    canvas.fill(Path(roundedRect: CGRect(origin: origin, size: brick), cornerRadius: 1.5), with: .color(Palette.gold))
                }
            }
        }
        .frame(height: 6 * 6 + 5 * 3)
        .accessibilityHidden(true)
    }
}

/// A small gold brick: something new, or something live.
struct BrickDot: View {
    var size: CGFloat = 10

    var body: some View {
        RoundedRectangle(cornerRadius: 2).fill(Palette.gold).frame(width: size, height: size)
    }
}
