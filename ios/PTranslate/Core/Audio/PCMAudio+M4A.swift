import AVFoundation

extension PCMAudio {
    /// The sample rate and bit rate of a shared file: what Voice Memos writes, which WhatsApp takes. WhatsApp refused
    /// the speech as it arrives, 16 kHz at 16 kbps ("This item can't be shared", 2026-11-27).
    static let sharedSampleRate = 48_000.0
    static let sharedBitRate = 64_000

    /// Writes the audio as AAC in an M4A file, the format messaging apps such as WhatsApp take as audio, to a new
    /// temporary file called `name`.m4a. A folder of its own keeps two files of the same name apart.
    @concurrent
    func m4aFile(named name: String) async throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name + ".m4a")
        guard let format = AVAudioFormat(standardFormatWithSampleRate: Double(sampleRate), channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0]
        else {
            throw CocoaError(.fileWriteUnknown)
        }
        for (index, sample) in samples.enumerated() {
            channel[index] = Float(sample) / 32_768
        }
        buffer.frameLength = AVAudioFrameCount(samples.count)

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: Self.sharedSampleRate,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: Self.sharedBitRate,
        ]
        // The file is finished when it is let go of, so it lives only inside this scope.
        do {
            let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            try Self.resample(buffer, to: file)
        }
        return url
    }

    /// Converts `input` to the file's sample rate and writes it, a chunk at a time.
    private static func resample(_ input: AVAudioPCMBuffer, to file: AVAudioFile) throws {
        guard let converter = AVAudioConverter(from: input.format, to: file.processingFormat),
              let chunk = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 8_192)
        else {
            throw CocoaError(.fileWriteUnknown)
        }
        // The converter pulls its input through this block, synchronously, inside convert(): it is handed the one
        // buffer, then told the audio has ended, so it lets go of what it holds back. Nothing here crosses a
        // thread, which is why the unsafe markings are sound.
        nonisolated(unsafe) var delivered = false
        nonisolated(unsafe) let source = input
        while true {
            var error: NSError?
            let status = converter.convert(to: chunk, error: &error) { _, status in
                if delivered {
                    status.pointee = .endOfStream
                    return nil
                }
                delivered = true
                status.pointee = .haveData
                return source
            }
            if let error { throw error }
            if chunk.frameLength > 0 {
                try file.write(from: chunk)
            }
            switch status {
            case .haveData: continue // the chunk was full: there is more
            case .endOfStream, .inputRanDry: return
            case .error: throw CocoaError(.fileWriteUnknown)
            @unknown default: throw CocoaError(.fileWriteUnknown)
            }
        }
    }
}
