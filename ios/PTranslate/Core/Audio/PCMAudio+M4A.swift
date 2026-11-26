import AVFoundation

extension PCMAudio {
    /// Writes the audio as AAC in an M4A file, the format messaging apps such as WhatsApp take as audio, to a new
    /// temporary file called `name`.m4a. A folder of its own keeps two files of the same name apart.
    @concurrent
    func m4aFile(named name: String) async throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name + ".m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: Double(sampleRate),
            AVNumberOfChannelsKey: 1,
        ]
        let format = AVAudioFormat(standardFormatWithSampleRate: Double(sampleRate), channels: 1)!
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0]
        else {
            throw CocoaError(.fileWriteUnknown)
        }
        for (index, sample) in samples.enumerated() {
            channel[index] = Float(sample) / 32_768
        }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        // The file is finished when it is let go of, so it lives only inside this scope.
        do {
            let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            try file.write(from: buffer)
        }
        return url
    }
}
