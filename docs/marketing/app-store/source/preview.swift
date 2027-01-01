// Cuts the App Store's app preview from footage of the app and the cards art.html draws:
//   swiftc -O preview.swift -o preview && ./preview <folder with v1.mov and v2.mov> <folder with card-*.png> out.mp4
// To Apple's rules (2026-12-31): 886 x 1920, 30 frames a second, H.264 at 10 to 12 Mbps, 15 to 30 seconds, and a stereo
// sound track, here silent: previews play muted, and a made-up voice would not be anyone's own.
import AVFoundation
import CoreGraphics
import ImageIO

let arguments = CommandLine.arguments
let (footage, cards, output) = (URL(fileURLWithPath: arguments[1]), URL(fileURLWithPath: arguments[2]), URL(fileURLWithPath: arguments[3]))
let size = CGSize(width: 886, height: 1920)
let fps = 30
let fade = 0.25

enum Source { case card(String), video(String, from: Double) }
/// What is shown, and for how long. The times into the footage are for the take they were cut from.
let cut: [(source: Source, seconds: Double)] = [
    (.card("card-1"), 2.0),
    (.video("v1", from: 13.4), 6.6), // Rosa's note, heard in English
    (.card("card-2"), 1.7),
    (.video("v1", from: 23.6), 8.0), // the answer, from recording it to delivered
    (.card("card-3"), 1.7),
    (.video("v2", from: 9.5), 7.4), // face to face, from listening to speaking
    (.card("card-4"), 2.0),
]

func image(_ name: String) -> CGImage {
    let source = CGImageSourceCreateWithURL(cards.appending(path: name + ".png") as CFURL, nil)!
    return CGImageSourceCreateImageAtIndex(source, 0, nil)!
}
var pictures: [String: CGImage] = [:]
var makers: [String: AVAssetImageGenerator] = [:]

func frame(_ source: Source, at t: Double) async throws -> CGImage {
    switch source {
    case .card(let name):
        if pictures[name] == nil { pictures[name] = image(name) }
        return pictures[name]!
    case .video(let name, let from):
        if makers[name] == nil {
            let maker = AVAssetImageGenerator(asset: AVURLAsset(url: footage.appending(path: name + ".mov")))
            maker.requestedTimeToleranceBefore = .zero
            maker.requestedTimeToleranceAfter = .zero
            makers[name] = maker
        }
        return try await makers[name]!.image(at: CMTime(seconds: from + t, preferredTimescale: 600)).image
    }
}

try? FileManager.default.removeItem(at: output)
let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: size.width, AVVideoHeightKey: size.height,
    AVVideoColorPropertiesKey: [
        AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
    ],
    AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: 11_000_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264High40, AVVideoExpectedSourceFrameRateKey: fps,
    ],
])
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
    kCVPixelBufferWidthKey as String: size.width, kCVPixelBufferHeightKey as String: size.height,
])
let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: [
    AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000,
])
video.expectsMediaDataInRealTime = false
writer.add(video)
writer.add(audio)
guard writer.startWriting() else { throw writer.error! }
writer.startSession(atSourceTime: .zero)

let total = cut.reduce(0) { $0 + $1.seconds }
let frames = Int((total * Double(fps)).rounded())
precondition((15...30).contains(total), "a preview is 15 to 30 seconds, not \(total)")

/// One second of silence at a time.
var format: CMAudioFormatDescription?
var description = AudioStreamBasicDescription(
    mSampleRate: 48_000, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
    mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 2, mBitsPerChannel: 16, mReserved: 0
)
CMAudioFormatDescriptionCreate(allocator: nil, asbd: &description, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &format)
func silence(second: Int, samples: Int) -> CMSampleBuffer {
    var block: CMBlockBuffer?
    CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: samples * 4, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: samples * 4, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
    CMBlockBufferFillDataBytes(with: 0, blockBuffer: block!, offsetIntoDestination: 0, dataLength: samples * 4)
    var buffer: CMSampleBuffer?
    CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block!, formatDescription: format!, sampleCount: samples, presentationTimeStamp: CMTime(value: CMTimeValue(second * 48_000), timescale: 48_000), packetDescriptions: nil, sampleBufferOut: &buffer)
    return buffer!
}

/// The writer holds one track back until the other catches up, so the sound goes in whenever it will take some, and is
/// never waited for while the picture is due.
var second = 0
func fillSound() {
    while second * fps < frames, audio.isReadyForMoreMediaData {
        audio.append(silence(second: second, samples: min(fps, frames - second * fps) * 48_000 / fps))
        second += 1
        if second * fps >= frames { audio.markAsFinished() }
    }
}

for n in 0..<frames {
    fillSound()
    var (index, t) = (0, Double(n) / Double(fps))
    while index < cut.count - 1, t >= cut[index].seconds - 1e-6 { t -= cut[index].seconds; index += 1 }
    var layers = [(try await frame(cut[index].source, at: t), 1.0)]
    // Each part fades in over the last picture of the one before.
    if index > 0, t < fade {
        layers = [(try await frame(cut[index - 1].source, at: cut[index - 1].seconds), 1), (layers[0].0, t / fade)]
    }
    var buffer: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
    CVPixelBufferLockBaseAddress(buffer!, [])
    let context = CGContext(
        data: CVPixelBufferGetBaseAddress(buffer!), width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
        bytesPerRow: CVPixelBufferGetBytesPerRow(buffer!), space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    )!
    context.interpolationQuality = .high
    for (picture, alpha) in layers {
        context.setAlpha(alpha)
        // Fills the width; the screen is a few points taller than the preview, and loses them at the bottom.
        let height = size.width * CGFloat(picture.height) / CGFloat(picture.width)
        context.draw(picture, in: CGRect(x: 0, y: size.height - height, width: size.width, height: height))
    }
    CVPixelBufferUnlockBaseAddress(buffer!, [])
    while !video.isReadyForMoreMediaData { fillSound(); try await Task.sleep(for: .milliseconds(2)) }
    adaptor.append(buffer!, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: CMTimeScale(fps)))
}
video.markAsFinished()
while second * fps < frames { fillSound(); try await Task.sleep(for: .milliseconds(2)) }
await writer.finishWriting()
if let error = writer.error { throw error }
print("\(output.lastPathComponent): \(total) seconds")
