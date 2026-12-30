import SwiftUI

/// Covers the app as it opens, picking up where the launch screen leaves off: its first frame is the launch screen's
/// picture (LaunchLockup), drawn in the same place. The first time, on the way to the welcome, it plays the intro: the
/// bricks fade back, are laid again one at a time, and the name rises under them. Otherwise it only fades. A tap skips
/// it. The timeline is the design's (docs/design/glaze/mark/HANDOFF.md, section 4).
struct LaunchCover: View {
    let playsIntro: Bool
    let onFinished: () -> Void

    /// How the cover leaves, over the app.
    static let fade = Animation.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.25)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var laying = false
    @State private var leaving = false

    /// The mark's grid, 1024 units, in points.
    private static let markSize: CGFloat = 204.8
    /// When the name has risen, and the cover can go.
    private static let introLength = Duration.milliseconds(1760)

    var body: some View {
        ZStack {
            Palette.glaze
            ZStack {
                ForEach(MarkBrick.all.indices, id: \.self) { index in
                    LaidBrick(index: index, laying: laying)
                }
            }
            .frame(width: Self.markSize, height: Self.markSize)
            .offset(y: -42)
            RisingName(laying: laying)
                .frame(height: 44)
                // Its line starts 78 points below the middle of the screen. SwiftUI sets the letters two pixels lower in
                // it than the launch screen's picture has them.
                .offset(y: 78 + 22 - 2.0 / 3)
        }
        // The launch screen's picture does not grow with the text size, so neither does the name here.
        .dynamicTypeSize(.large)
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { leaving = true }
        // White status bar text on the glaze, as on the launch screen. It is given back before the cover fades, so that
        // the app is never seen changing colours underneath.
        .preferredColorScheme(playsIntro && !leaving ? .dark : nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Brand.name))
        .accessibilityAddTraits(.isImage)
        .task {
            guard playsIntro else { return onFinished() }
            guard !reduceMotion else { return leaving = true }
            laying = true
            do {
                try await Task.sleep(for: Self.introLength)
                leaving = true
            } catch {
                // Skipped: the cover is already on its way out.
            }
        }
        .task(id: leaving) {
            guard leaving else { return }
            try? await Task.sleep(for: .milliseconds(50))
            onFinished()
        }
    }
}

/// How far a piece of the cover is from its place in the finished picture.
private struct Placement {
    var opacity = 1.0
    var scale = 1.0
    var drop = 0.0
}

private let easeOut = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.22, y: 0.61), endControlPoint: UnitPoint(x: 0.36, y: 1))
/// The launch screen's frame is held this long, then everything fades back.
private let hold = 0.2
private let fadeBack = 0.16

private struct LaidBrick: View {
    let index: Int
    let laying: Bool

    private static let bricks = MarkBrick.all.map { (shape: MarkBrickShape(brick: $0, viewBox: MarkBrick.viewBox), bounds: $0.path.boundingRect) }
    private static let layTime = 0.42

    var body: some View {
        let brick = Self.bricks[index]
        let anchor = UnitPoint(x: brick.bounds.midX / MarkBrick.viewBox.width, y: brick.bounds.midY / MarkBrick.viewBox.height)
        // Each brick waits its turn, 75 ms after the one before.
        let wait = Double(index) * 0.075
        brick.shape
            .fill(index < MarkBrick.firstVoiceCount ? Palette.gold : Palette.onGlaze)
            .keyframeAnimator(initialValue: Placement(), trigger: laying) { view, placement in
                view
                    .scaleEffect(placement.scale, anchor: anchor)
                    .offset(y: placement.drop)
                    .opacity(placement.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(1, duration: hold)
                    LinearKeyframe(0.2, duration: fadeBack, timingCurve: easeOut)
                    LinearKeyframe(0.2, duration: wait)
                    LinearKeyframe(1, duration: Self.layTime, timingCurve: easeOut)
                }
                KeyframeTrack(\.scale) {
                    LinearKeyframe(1, duration: hold + fadeBack + wait)
                    MoveKeyframe(0.9)
                    LinearKeyframe(1, duration: Self.layTime, timingCurve: easeOut)
                }
                KeyframeTrack(\.drop) {
                    LinearKeyframe(0, duration: hold + fadeBack + wait)
                    MoveKeyframe(2.8)
                    LinearKeyframe(0, duration: Self.layTime, timingCurve: easeOut)
                }
            }
    }
}

private struct RisingName: View {
    let laying: Bool

    /// The name comes back as the last bricks are laid.
    private static let start = 1.26
    private static let rise = 0.5

    var body: some View {
        Wordmark(size: 36, color: Palette.onGlaze)
            .fixedSize()
            .keyframeAnimator(initialValue: Placement(), trigger: laying) { view, placement in
                view.offset(y: placement.drop).opacity(placement.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(1, duration: hold)
                    LinearKeyframe(0, duration: fadeBack, timingCurve: easeOut)
                    LinearKeyframe(0, duration: Self.start - hold - fadeBack)
                    LinearKeyframe(1, duration: Self.rise, timingCurve: easeOut)
                }
                KeyframeTrack(\.drop) {
                    LinearKeyframe(0, duration: Self.start)
                    MoveKeyframe(10)
                    LinearKeyframe(0, duration: Self.rise, timingCurve: easeOut)
                }
            }
    }
}
