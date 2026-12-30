// Draws the app icon, light, dark and tinted, into the asset catalog from the mark's geometry
// (docs/design/glaze/mark/assets/mark.ts). The handoff's icons have the S at 86% of the height, which looked too tall
// on a home screen; here it is `scale` of that. Run it again to change the size:
//
//     swift ios/scripts/render-icon.swift
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The size of the S against the handoff's icon: two thirds of the icon's height.
let scale: CGFloat = 0.78

let root = URL(fileURLWithPath: CommandLine.arguments[0])
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let icons = root.appendingPathComponent("ios/PTranslate/Assets.xcassets/AppIcon.appiconset")
let geometry = try String(contentsOf: root.appendingPathComponent("docs/design/glaze/mark/assets/mark.ts"), encoding: .utf8)

func color(_ hex: UInt32) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255,
        alpha: 1
    )
}

/// The shorter arc of an SVG path's `A`; `sweep` is its last flag.
func addArc(_ path: CGMutablePath, to end: CGPoint, radius: CGFloat, sweep: Bool) {
    let start = path.currentPoint
    let (dx, dy) = (end.x - start.x, end.y - start.y)
    let chord = hypot(dx, dy)
    let toCenter = (radius * radius - chord * chord / 4).squareRoot() / chord * (sweep ? 1 : -1)
    let center = CGPoint(x: (start.x + end.x) / 2 - dy * toCenter, y: (start.y + end.y) / 2 + dx * toCenter)
    path.addArc(
        center: center, radius: radius,
        startAngle: atan2(start.y - center.y, start.x - center.x), endAngle: atan2(end.y - center.y, end.x - center.x),
        clockwise: !sweep
    )
}

let bricks = geometry.matches(of: #/'M(\S+) (\S+)A249 249 0 0 1 (\S+) (\S+)L(\S+) (\S+)A111 111 0 0 0 (\S+) (\S+)Z'/#).map { match in
    func point(_ x: Substring, _ y: Substring) -> CGPoint { CGPoint(x: Double(x)!, y: Double(y)!) }
    let path = CGMutablePath()
    path.move(to: point(match.1, match.2))
    addArc(path, to: point(match.3, match.4), radius: 249, sweep: true)
    path.addLine(to: point(match.5, match.6))
    addArc(path, to: point(match.7, match.8), radius: 111, sweep: false)
    path.closeSubpath()
    return path
}
precondition(bricks.count == 10, "mark.ts should have ten bricks")

for (name, ground, first, second) in [
    ("icon-1024", color(0xF2B23A), color(0x1A4BB0), color(0x0D2A6B)),
    ("icon-1024-dark", color(0x0B1633), color(0xF2B23A), color(0xFCE7B5)),
    ("icon-1024-tinted", color(0x242424), color(0xFFFFFF), color(0xBABABA)),
] {
    // No alpha channel, which the App Store requires of the icon.
    let ctx = CGContext(
        data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
    ctx.setFillColor(ground)
    ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
    // About the middle, with y pointing down as in the SVGs.
    ctx.translateBy(x: 512, y: 512)
    ctx.scaleBy(x: scale, y: -scale)
    ctx.translateBy(x: -512, y: -512)
    ctx.setLineWidth(18)
    ctx.setLineJoin(.round)
    for (index, brick) in bricks.enumerated() {
        ctx.setFillColor(index < 5 ? first : second)
        ctx.setStrokeColor(index < 5 ? first : second)
        ctx.addPath(brick)
        ctx.drawPath(using: .fillStroke)
    }
    let file = CGImageDestinationCreateWithURL(icons.appendingPathComponent("\(name).png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(file, ctx.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(file), "could not write \(name)")
    print("wrote \(name).png")
}
