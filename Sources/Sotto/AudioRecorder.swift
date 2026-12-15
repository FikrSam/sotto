import AVFoundation

/// Records 16 kHz mono 16-bit WAV, the format Whisper wants, straight to a temp file.
final class AudioRecorder {
    struct Take {
        let url: URL
        let duration: TimeInterval
    }

    enum Failure: LocalizedError {
        case couldNotStart
        var errorDescription: String? { "Microphone unavailable" }
    }

    private var recorder: AVAudioRecorder?

    func start() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("sotto-\(UUID().uuidString).wav")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
        let r = try AVAudioRecorder(url: url, settings: settings)
        r.isMeteringEnabled = true
        guard r.record() else { throw Failure.couldNotStart }
        recorder = r
    }

    /// Current loudness, 0...1.
    func level() -> CGFloat {
        guard let r = recorder else { return 0 }
        r.updateMeters()
        let db = CGFloat(r.averagePower(forChannel: 0))
        return max(0, min(1, (db + 50) / 45))
    }

    var duration: TimeInterval { recorder?.currentTime ?? 0 }

    func stop() -> Take? {
        guard let r = recorder else { return nil }
        let take = Take(url: r.url, duration: r.currentTime)
        r.stop()
        recorder = nil
        return take
    }

    func cancel() {
        if let take = stop() { try? FileManager.default.removeItem(at: take.url) }
    }
}
