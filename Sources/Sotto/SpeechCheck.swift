import AVFoundation
import SoundAnalysis

/// Keeps silence out of your text. Speech engines invent words when nobody
/// talks ("Thank you."), and Whisper repeats its spelling hints ("Sotto").
enum SpeechCheck {
    /// Measured on short clips: room noise, fans, breaths and key clicks score
    /// up to 0.03; the weakest voice, a whispered "Yes", scores 0.10.
    static let threshold = 0.06
    private static let window = 1.5

    /// Is anyone talking in this recording? Uses the sound classifier built
    /// into macOS: on-device, nothing to download. When it can't tell, yes.
    static func hasSpeech(_ audio: URL) async -> Bool {
        await Task.detached(priority: .userInitiated) { score(audio).map { $0 >= threshold } ?? true }.value
    }

    /// The strongest voice score, 0...1. Stops at the first clear voice, so
    /// long dictations don't wait. Nil if the recording couldn't be checked.
    static func score(_ audio: URL) -> Double? {
        guard let file = try? AVAudioFile(forReading: audio), file.length > 0,
              let request = try? SNClassifySoundRequest(classifierIdentifier: .version1) else { return nil }
        let format = file.processingFormat
        request.windowDuration = CMTime(seconds: window, preferredTimescale: 16_000)
        request.overlapFactor = 0.5
        let analyzer = SNAudioStreamAnalyzer(format: format)
        let listener = Listener()
        guard (try? analyzer.add(request, withObserver: listener)) != nil else { return nil }

        let chunk = AVAudioFrameCount((window + 0.1) * format.sampleRate)
        var position: AVAudioFramePosition = 0
        while position < file.length, (listener.best ?? 0) < threshold {
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk),
                  (try? file.read(into: buffer, frameCount: chunk)) != nil, buffer.frameLength > 0 else { return nil }
            // A clip shorter than one window is padded with silence.
            if buffer.frameLength < chunk, let channels = buffer.floatChannelData {
                let have = Int(buffer.frameLength)
                for c in 0..<Int(format.channelCount) {
                    (channels[c] + have).update(repeating: 0, count: Int(chunk) - have)
                }
                buffer.frameLength = chunk
            }
            analyzer.analyze(buffer, atAudioFramePosition: position)
            position += AVAudioFramePosition(chunk)
        }
        analyzer.completeAnalysis()
        return listener.best
    }

    /// Nothing but hint words came back: maybe said, maybe repeated.
    static func isOnlyHints(_ text: String, _ hints: [String]) -> Bool {
        var rest = words(text)
        guard !rest.isEmpty else { return false }
        for hint in hints.map(words).sorted(by: { $0.count > $1.count }) where !hint.isEmpty {
            while let at = rest.indices.first(where: { Array(rest[$0...].prefix(hint.count)) == hint }) {
                rest.removeSubrange(at..<(at + hint.count))
            }
        }
        return rest.isEmpty
    }

    /// What speech engines make up when there's nothing to hear.
    static func isInvented(_ text: String) -> Bool {
        let t = words(text).joined(separator: " ")
        return ["", "thank", "thank you", "thanks for watching", "thank you for watching", "you", "bye"].contains(t)
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }

    private final class Listener: NSObject, SNResultsObserving {
        static let voices: Set<String> = ["speech", "whispering", "shout", "yell", "children_shouting", "singing", "babble"]
        var best: Double?

        func request(_ request: SNRequest, didProduce result: SNResult) {
            guard let result = result as? SNClassificationResult else { return }
            let score = result.classifications.filter { Self.voices.contains($0.identifier) }.map(\.confidence).max() ?? 0
            best = max(best ?? 0, score)
        }
    }
}
