import AVFoundation
import Testing
@testable import PTranslate

struct PCMAudioM4ATests {
    @Test func writesAnM4AFileOfTheSameLengthNamedAsAsked() async throws {
        let tone = PCMAudio(samples: (0..<32_000).map { Int16(8_000 * sin(Double($0) / 10)) }, sampleRate: 16_000)

        let url = try await tone.m4aFile(named: "Shinar (Spanish)")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        #expect(url.lastPathComponent == "Shinar (Spanish).m4a")
        let file = try AVAudioFile(forReading: url)
        #expect(file.fileFormat.settings[AVFormatIDKey] as? UInt32 == kAudioFormatMPEG4AAC)
        let seconds = Double(file.length) / file.fileFormat.sampleRate
        #expect(abs(seconds - 2) < 0.1, "the file is \(seconds) s long; the audio is 2 s")
    }
}
