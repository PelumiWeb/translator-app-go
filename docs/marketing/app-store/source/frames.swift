// Pulls still frames out of a video, to check it by eye:  swift frames.swift in.mov outdir every-seconds
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
let asset = AVURLAsset(url: URL(fileURLWithPath: arguments[1]))
let length = try await asset.load(.duration).seconds
let step = Double(arguments[3])!
let maker = AVAssetImageGenerator(asset: asset)
maker.requestedTimeToleranceBefore = .zero
maker.requestedTimeToleranceAfter = .zero
maker.maximumSize = CGSize(width: 0, height: 560)
print("length", length)
for (n, t) in stride(from: 0, to: length, by: step).enumerated() {
    let image = try await maker.image(at: CMTime(seconds: t, preferredTimescale: 600)).image
    let file = URL(fileURLWithPath: arguments[2]).appending(path: String(format: "%03d.png", n))
    let out = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(out, image, nil)
    CGImageDestinationFinalize(out)
}
