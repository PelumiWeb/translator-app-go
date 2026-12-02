// Draws the app icon and the launch screen's mark into the asset catalog, from the logo's geometry in
// docs/design/pearl/README.md ("Logo and splash"). The launch mark is in Glaze's colours, by day and at night
// (docs/design/glaze); the icon is still Pearl's, until a Glaze icon is chosen. Run it again if the logo changes:
//
//     swift ios/scripts/render-brand.swift
//
// Drawn here rather than converted from the SVGs, since converting needs a tool this Mac does not have.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let assets = URL(fileURLWithPath: CommandLine.arguments[0])
    .deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("PTranslate/Assets.xcassets")

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

/// The mark's colours: the horizon, the two voices (theirs on the left, yours on the right), and their overlap.
struct MarkColours {
    let line: CGColor
    let left: CGColor
    let right: CGColor
    let lens: CGColor
}

let petrol = color(0x0E2426)
let pearl = MarkColours(line: color(0xF3EEE4, alpha: 0.5), left: color(0x7FD1C1), right: color(0xF3EEE4), lens: color(0xB9E0D3))
// Palette.swift's ink2, gold, bubbleMine and onGlaze2, as ShinarMark draws them.
let glazeDay = MarkColours(line: color(0x4A5878), left: color(0xF2B23A), right: color(0x1A4BB0), lens: color(0xDCE5F6))
let glazeNight = MarkColours(line: color(0xA9B7D6), left: color(0xF2B23A), right: color(0x2A5FD0), lens: color(0xDCE5F6))

/// The mark in the logo's own units: circles of radius 22 at (46, 40) and (74, 40), their overlap in its own colour,
/// and a horizon line at y = 62. The context is already scaled and moved to those units.
func drawMark(_ ctx: CGContext, _ colours: MarkColours) {
    ctx.setStrokeColor(colours.line)
    ctx.setLineWidth(2.5)
    ctx.setLineCap(.round)
    ctx.strokeLineSegments(between: [CGPoint(x: 8, y: 62), CGPoint(x: 112, y: 62)])

    let left = CGRect(x: 46 - 22, y: 40 - 22, width: 44, height: 44)
    let right = CGRect(x: 74 - 22, y: 40 - 22, width: 44, height: 44)
    ctx.setFillColor(colours.left)
    ctx.fillEllipse(in: left)
    ctx.setFillColor(colours.right)
    ctx.fillEllipse(in: right)
    ctx.saveGState()
    ctx.addEllipse(in: left)
    ctx.clip()
    ctx.setFillColor(colours.lens)
    ctx.fillEllipse(in: right)
    ctx.restoreGState()
}

/// A bitmap `width` by `height` pixels, drawn with y pointing down as in the SVGs. An opaque one has no alpha
/// channel, which the App Store requires of the icon.
func render(width: Int, height: Int, opaque: Bool, to path: String, draw: (CGContext) -> Void) throws {
    let info = opaque ? CGImageAlphaInfo.noneSkipLast : CGImageAlphaInfo.premultipliedLast
    guard let ctx = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info.rawValue
    ) else { throw CocoaError(.fileWriteUnknown) }
    ctx.translateBy(x: 0, y: CGFloat(height))
    ctx.scaleBy(x: 1, y: -1)
    draw(ctx)

    let url = assets.appendingPathComponent(path)
    guard let image = ctx.makeImage(),
          let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(file, image, nil)
    guard CGImageDestinationFinalize(file) else { throw CocoaError(.fileWriteUnknown) }
    print("wrote \(path)")
}

// The icon: full bleed petrol, the mark centred at the scale of shinar-app-icon-1024.svg. iOS rounds the corners.
try render(width: 1024, height: 1024, opaque: true, to: "AppIcon.appiconset/AppIcon.png") { ctx in
    ctx.setFillColor(petrol)
    ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
    ctx.translateBy(x: 512, y: 512)
    ctx.scaleBy(x: 5.9, y: 5.9)
    ctx.translateBy(x: -60, y: -41)
    drawMark(ctx, pearl)
}

// The launch screen's mark: 135 points wide (the logo's 108 units), centred by iOS on the launch background, one
// for the day and one for the night. The canvas is 63 points tall so it is whole pixels at 2x and 3x.
for (suffix, colours) in [("", glazeDay), ("-dark", glazeNight)] {
    for scale in [2, 3] {
        try render(width: 135 * scale, height: 63 * scale, opaque: false, to: "LaunchMark.imageset/LaunchMark\(suffix)@\(scale)x.png") { ctx in
            let unit = 135.0 / 108.0 * CGFloat(scale)
            ctx.translateBy(x: 0, y: 0.25 * CGFloat(scale))
            ctx.scaleBy(x: unit, y: unit)
            ctx.translateBy(x: -6, y: -16)
            drawMark(ctx, colours)
        }
    }
}
