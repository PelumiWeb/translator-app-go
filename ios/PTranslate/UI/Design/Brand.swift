import SwiftUI

/// The app's name and logo (docs/design/glaze/mark).
enum Brand {
    /// From the display name, `APP_NAME` in the project's build settings: the one place the name is written, since
    /// it waits on a trademark check (ADR 0021).
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Shinar"
    /// The website, with the terms, the privacy page and invitations: `SITE_HOST` in the project's build settings,
    /// which the Associated Domains entitlement names too, and `SITE_URL` in web/lib/site.ts. Change them together,
    /// as when the domain comes.
    static let website = URL(string: "https://" + (Bundle.main.object(forInfoDictionaryKey: "SiteHost") as? String ?? ""))!
}

/// The mark: an S laid in ten bricks, the first voice on top and the second below. In the screen's colours unless told
/// it is on glaze. Sized by its height, keeping its proportions.
struct ShinarMark: View {
    var first = Palette.markFirst
    var second = Palette.markSecond

    var body: some View {
        ZStack {
            ForEach(MarkBrick.all.indices, id: \.self) { index in
                MarkBrickShape(brick: MarkBrick.all[index], viewBox: MarkBrick.tightViewBox)
                    .fill(index < MarkBrick.firstVoiceCount ? first : second)
            }
        }
        .aspectRatio(MarkBrick.tightViewBox.width / MarkBrick.tightViewBox.height, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Two people talking: gold for them on the left and glaze for you on the right, overlapping above a horizon line.
/// An illustration for the welcome and the empty Chats screen, not the logo.
struct TwoVoices: View {
    var body: some View {
        Canvas { canvas, size in
            // The drawing's viewBox is 108 by 50 units, from (6, 16).
            let unit = size.width / 108
            func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: (x - 6) * unit, y: (y - 16) * unit) }
            func circle(_ center: CGPoint) -> Path {
                let radius = 22 * unit
                return Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            }

            var line = Path()
            line.move(to: point(8, 62))
            line.addLine(to: point(112, 62))
            canvas.stroke(line, with: .color(Palette.ink2), style: StrokeStyle(lineWidth: 2.5 * unit, lineCap: .round))

            let left = circle(point(46, 40))
            let right = circle(point(74, 40))
            canvas.fill(left, with: .color(Palette.gold))
            canvas.fill(right, with: .color(Palette.bubbleMine))
            canvas.clip(to: left)
            canvas.fill(right, with: .color(Palette.onGlaze2))
        }
        .aspectRatio(108 / 50, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The name as the logo writes it: lowercase, Funnel Display, tracked in.
struct Wordmark: View {
    let size: CGFloat
    var color = Palette.ink

    var body: some View {
        Text(Brand.name.lowercased())
            .font(.display(size, relativeTo: .title))
            .tracking(-0.02 * size)
            .foregroundStyle(color)
            .accessibilityLabel(Brand.name)
    }
}

/// The mark and the name side by side, as at the top of the welcome.
struct Lockup: View {
    /// Grows with the name beside it.
    @ScaledMetric(relativeTo: .title) private var markHeight = 32

    var body: some View {
        HStack(spacing: 10) {
            ShinarMark().frame(height: markHeight)
            Wordmark(size: 22)
        }
        .accessibilityElement(children: .combine)
    }
}
