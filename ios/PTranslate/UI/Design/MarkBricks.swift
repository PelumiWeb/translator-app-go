import SwiftUI

/// One brick of the mark, on its 1024 by 1024 grid (docs/design/glaze/mark/assets/mark.ts): an outer arc, a straight
/// side, an inner arc back, and the other side.
struct MarkBrick: Sendable {
    let outerStart: CGPoint
    let outerEnd: CGPoint
    let innerStart: CGPoint
    let innerEnd: CGPoint

    /// The whole grid, with the mark in its middle: the launch screen.
    static let viewBox = CGRect(x: 0, y: 0, width: 1024, height: 1024)
    /// Cropped to the mark: the logo inside the app.
    static let tightViewBox = CGRect(x: 248, y: 65, width: 528, height: 894)
    /// The bricks of the first voice; the rest are the second's.
    static let firstVoiceCount = 5

    /// The ten bricks, in the order they are laid.
    static let all = [
        MarkBrick(outerStart: CGPoint(x: 632.5, y: 114.1), outerEnd: CGPoint(x: 748.6, y: 254.5), innerStart: CGPoint(x: 613.9, y: 288), innerEnd: CGPoint(x: 574.3, y: 240.1)),
        MarkBrick(outerStart: CGPoint(x: 417.7, y: 101.5), outerEnd: CGPoint(x: 599.8, y: 99), innerStart: CGPoint(x: 541.6, y: 225), innerEnd: CGPoint(x: 479.4, y: 225.9)),
        MarkBrick(outerStart: CGPoint(x: 273.3, y: 261.1), outerEnd: CGPoint(x: 385.5, y: 117.6), innerStart: CGPoint(x: 447.2, y: 241.9), innerEnd: CGPoint(x: 408.9, y: 290.9)),
        MarkBrick(outerStart: CGPoint(x: 307.2, y: 473.6), outerEnd: CGPoint(x: 265.6, y: 296.3), innerStart: CGPoint(x: 401.2, y: 326.1), innerEnd: CGPoint(x: 415.4, y: 386.6)),
        MarkBrick(outerStart: CGPoint(x: 494, y: 580.3), outerEnd: CGPoint(x: 329.7, y: 501.6), innerStart: CGPoint(x: 437.9, y: 414.7), innerEnd: CGPoint(x: 494, y: 441.5)),
        MarkBrick(outerStart: CGPoint(x: 530, y: 443.7), outerEnd: CGPoint(x: 694.3, y: 522.4), innerStart: CGPoint(x: 586.1, y: 609.3), innerEnd: CGPoint(x: 530, y: 582.5)),
        MarkBrick(outerStart: CGPoint(x: 716.8, y: 550.4), outerEnd: CGPoint(x: 758.4, y: 727.7), innerStart: CGPoint(x: 622.8, y: 697.9), innerEnd: CGPoint(x: 608.6, y: 637.4)),
        MarkBrick(outerStart: CGPoint(x: 750.7, y: 762.9), outerEnd: CGPoint(x: 638.5, y: 906.4), innerStart: CGPoint(x: 576.8, y: 782.1), innerEnd: CGPoint(x: 615.1, y: 733.1)),
        MarkBrick(outerStart: CGPoint(x: 606.3, y: 922.5), outerEnd: CGPoint(x: 424.2, y: 925), innerStart: CGPoint(x: 482.4, y: 799), innerEnd: CGPoint(x: 544.6, y: 798.1)),
        MarkBrick(outerStart: CGPoint(x: 391.5, y: 909.9), outerEnd: CGPoint(x: 275.4, y: 769.5), innerStart: CGPoint(x: 410.1, y: 736), innerEnd: CGPoint(x: 449.7, y: 783.9)),
    ]

    /// The brick on the grid. A stroke of its own colour is what rounds its corners; it is joined to the brick here, so
    /// that a faded brick is one even tone.
    var path: Path {
        var path = Path()
        path.move(to: outerStart)
        path.addMinorArc(from: outerStart, to: outerEnd, radius: 249, clockwise: true)
        path.addLine(to: innerStart)
        path.addMinorArc(from: innerStart, to: innerEnd, radius: 111, clockwise: false)
        path.closeSubpath()
        return path.union(path.strokedPath(StrokeStyle(lineWidth: 18, lineJoin: .round)))
    }
}

/// A brick in its place in the mark, with `viewBox` filling the frame.
struct MarkBrickShape: Shape {
    private let path: Path
    private let viewBox: CGRect

    init(brick: MarkBrick, viewBox: CGRect) {
        path = brick.path
        self.viewBox = viewBox
    }

    func path(in rect: CGRect) -> Path {
        path.applying(
            CGAffineTransform(translationX: rect.minX, y: rect.minY)
                .scaledBy(x: rect.width / viewBox.width, y: rect.height / viewBox.height)
                .translatedBy(x: -viewBox.minX, y: -viewBox.minY)
        )
    }
}

private extension Path {
    /// The shorter arc between two points, as an SVG path's `A` draws it. `clockwise` is as seen on the screen.
    mutating func addMinorArc(from start: CGPoint, to end: CGPoint, radius: CGFloat, clockwise: Bool) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let chord = hypot(dx, dy)
        let toCenter = (radius * radius - chord * chord / 4).squareRoot() / chord * (clockwise ? 1 : -1)
        let center = CGPoint(x: (start.x + end.x) / 2 - dy * toCenter, y: (start.y + end.y) / 2 + dx * toCenter)
        addArc(
            center: center,
            radius: radius,
            startAngle: .radians(atan2(start.y - center.y, start.x - center.x)),
            endAngle: .radians(atan2(end.y - center.y, end.x - center.x)),
            // SwiftUI means clockwise with y pointing up; on the screen it points down.
            clockwise: !clockwise
        )
    }
}
