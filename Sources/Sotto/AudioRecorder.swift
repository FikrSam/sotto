import AVFoundation

/// Records 16 kHz mono 16-bit audio, the format Whisper and Apple's model
/// want. Built on a live audio stream so nothing at the start gets clipped:
///
/// - While the mic is warm, the last half-second is kept in a small rolling
///   buffer and prepended to the next take, so a word said as you press the
///   key is still caught.
/// - After a take, the mic stays warm for `warmFor` seconds (quick follow-ups
///   and Bluetooth mics start instantly), then turns off. `alwaysWarm` keeps
///   it on while Sotto runs.
final class AudioRecorder {
    struct Take {
        let url: URL
        let duration: TimeInterval
    }

    enum Failure: LocalizedError {
        case couldNotStart
        var errorDescription: String? { "Microphone unavailable" }
    }

    /// The format every take is written in.
    static let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000,
                                      channels: 1, interleaved: true)!

    /// Called on the audio thread with each converted chunk while recording.
    var onBuffer: ((AVAudioPCMBuffer) -> Void)?
    var warmFor: TimeInterval = 30
    var alwaysWarm = false {
        didSet {
            if alwaysWarm { try? warmUp() } else if !recording { scheduleCoolDown() }
        }
    }

    private let engine = AVAudioEngine()
    private var converter: AVAudioConverter?
    private let lock = NSLock()
    private var recording = false
    private var samples: [Int16] = []
    private var ring: [Int16] = []
    private let preRoll = 8_000 // 0.5 s at 16 kHz
    private var currentLevel: CGFloat = 0
    private var coolDown: Timer?
    private var configObserver: NSObjectProtocol?

    init() {
        // The input device changed (AirPods connected, etc.): rebuild next time.
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.engine.inputNode.removeTap(onBus: 0)
            self.engine.stop()
            self.converter = nil
            if self.recording || self.alwaysWarm { try? self.warmUp() }
        }
    }

    var isWarm: Bool { engine.isRunning }

    /// Opens the mic and starts filling the pre-roll buffer.
    func warmUp() throws {
        coolDown?.invalidate()
        guard !engine.isRunning else { return }
        let input = engine.inputNode
        let inFormat = input.outputFormat(forBus: 0)
        guard inFormat.sampleRate > 0, inFormat.channelCount > 0,
              let converter = AVAudioConverter(from: inFormat, to: Self.format) else {
            throw Failure.couldNotStart
        }
        self.converter = converter
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: inFormat) { [weak self] buffer, _ in
            self?.handle(buffer)
        }
        engine.prepare()
        try engine.start()
    }

    func start() throws {
        try warmUp()
        lock.lock()
        samples = ring // the half-second before the key press
        ring.removeAll(keepingCapacity: true)
        recording = true
        currentLevel = 0
        lock.unlock()
        if let onBuffer, let lead = Self.buffer(from: samples) { onBuffer(lead) }
    }

    /// Current loudness, 0...1 (-50...-5 dB).
    func level() -> CGFloat {
        lock.lock(); defer { lock.unlock() }
        return currentLevel
    }

    var duration: TimeInterval {
        lock.lock(); defer { lock.unlock() }
        return Double(samples.count) / Self.format.sampleRate
    }

    func stop() -> Take? {
        lock.lock()
        guard recording else { lock.unlock(); return nil }
        recording = false
        let take = samples
        samples = []
        lock.unlock()
        scheduleCoolDown()

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("sotto-\(UUID().uuidString).wav")
        guard let buffer = Self.buffer(from: take),
              let file = try? AVAudioFile(forWriting: url, settings: Self.format.settings,
                                          commonFormat: .pcmFormatInt16, interleaved: true),
              (try? file.write(from: buffer)) != nil else { return nil }
        return Take(url: url, duration: Double(take.count) / Self.format.sampleRate)
    }

    func cancel() {
        lock.lock()
        recording = false
        samples = []
        lock.unlock()
        scheduleCoolDown()
    }

    private func scheduleCoolDown() {
        coolDown?.invalidate()
        guard !alwaysWarm else { return }
        coolDown = Timer.scheduledTimer(withTimeInterval: warmFor, repeats: false) { [weak self] _ in
            guard let self, !self.recording, !self.alwaysWarm else { return }
            self.engine.inputNode.removeTap(onBus: 0)
            self.engine.stop()
            self.lock.lock()
            self.ring.removeAll()
            self.lock.unlock()
        }
    }

    // MARK: Audio thread

    private func handle(_ input: AVAudioPCMBuffer) {
        guard let converter else { return }
        let ratio = Self.format.sampleRate / input.format.sampleRate
        let capacity = AVAudioFrameCount(Double(input.frameLength) * ratio) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: capacity) else { return }
        var fed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if fed { status.pointee = .noDataNow; return nil }
            fed = true
            status.pointee = .haveData
            return input
        }
        guard error == nil, out.frameLength > 0, let data = out.int16ChannelData?[0] else { return }
        let chunk = UnsafeBufferPointer(start: data, count: Int(out.frameLength))

        var sum: Float = 0
        for s in chunk { let v = Float(s) / 32_768; sum += v * v }
        let rms = sqrt(sum / Float(chunk.count))
        let db = 20 * log10(max(rms, 0.000_01))
        let level = CGFloat(max(0, min(1, (db + 50) / 45)))

        lock.lock()
        currentLevel = level
        let isRecording = recording
        if isRecording {
            samples.append(contentsOf: chunk)
        } else {
            ring.append(contentsOf: chunk)
            if ring.count > preRoll { ring.removeFirst(ring.count - preRoll) }
        }
        lock.unlock()
        if isRecording { onBuffer?(out) }
    }

    private static func buffer(from samples: [Int16]) -> AVAudioPCMBuffer? {
        guard !samples.isEmpty,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let data = buffer.int16ChannelData?[0] else { return nil }
        samples.withUnsafeBufferPointer { data.update(from: $0.baseAddress!, count: samples.count) }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        return buffer
    }
}
