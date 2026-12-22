import Foundation
import FluidAudio
import OSLog
import WhisperKit

private let log = Logger(subsystem: "app.sotto.mac", category: "models")

/// Free speech models you download once and run on this Mac, offline.
enum LocalModel: String, CaseIterable {
    case parakeet, whisper
}

/// Whisper comes in sizes: smaller is faster, larger is more accurate.
enum WhisperSize: String, CaseIterable, Identifiable {
    case small, turbo

    var id: String { rawValue }
    var title: String { self == .small ? "Small" : "Large v3 Turbo" }
    var megabytes: Int { self == .small ? 217 : 627 }
    /// The folder name in argmaxinc/whisperkit-coreml.
    var variant: String { self == .small ? "openai_whisper-small_216MB" : "openai_whisper-large-v3-v20240930_626MB" }

    static var current: WhisperSize { WhisperSize(rawValue: Prefs.string(Prefs.whisperSize)) ?? .turbo }
}

/// Downloads, loads and runs the local models. One copy for the whole app.
@MainActor
final class LocalModels: ObservableObject {
    static let shared = LocalModels()

    enum State: Equatable {
        case unsupported, missing, downloading(Double), preparing, installed
    }

    @Published private(set) var parakeet: State = .missing
    @Published private(set) var whisper: State = .missing
    @Published private(set) var errors: [LocalModel: String] = [:]

    private let runner = ModelRunner()
    private var jobs: [LocalModel: Task<Void, Never>] = [:]

    private init() { refresh() }

    func state(_ model: LocalModel) -> State { model == .parakeet ? parakeet : whisper }
    func isInstalled(_ model: LocalModel) -> Bool { state(model) == .installed }

    /// Megabytes the download takes.
    func size(_ model: LocalModel) -> Int { model == .parakeet ? 490 : WhisperSize.current.megabytes }

    /// Reads what's on disk.
    func refresh() {
        if jobs[.parakeet] == nil {
            parakeet = !SystemInfo.isAppleSilicon ? .unsupported
                : ModelRunner.parakeetOnDisk ? .installed : .missing
        }
        if jobs[.whisper] == nil {
            whisper = ModelRunner.whisperFolder(WhisperSize.current) != nil ? .installed : .missing
        }
    }

    // MARK: Download

    /// Started by the user. The model then loads, so the first dictation is quick.
    func download(_ model: LocalModel) {
        guard jobs[model] == nil else { return }
        errors[model] = nil
        set(model, .downloading(0))
        let size = WhisperSize.current
        jobs[model] = Task {
            do {
                switch model {
                case .parakeet:
                    try await runner.downloadParakeet { fraction, compiling in
                        Task { @MainActor in self.set(.parakeet, compiling ? .preparing : .downloading(fraction)) }
                    }
                case .whisper:
                    try await runner.downloadWhisper(size) { fraction in
                        Task { @MainActor in
                            if case .downloading = self.whisper { self.set(.whisper, .downloading(fraction)) }
                        }
                    }
                    set(.whisper, .preparing)
                    try await runner.loadWhisper(size)
                }
                log.notice("\(model.rawValue, privacy: .public) ready")
            } catch is CancellationError {
            } catch {
                log.error("\(model.rawValue, privacy: .public) download failed: \(error.localizedDescription, privacy: .public)")
                errors[model] = Self.readable(error)
            }
            jobs[model] = nil
            refresh()
        }
    }

    func cancel(_ model: LocalModel) {
        jobs[model]?.cancel()
        jobs[model] = nil
        refresh()
    }

    /// Frees the disk space. The model can be downloaded again any time.
    func remove(_ model: LocalModel) {
        cancel(model)
        Task {
            await runner.unload(model)
            switch model {
            case .parakeet: try? FileManager.default.removeItem(at: ModelRunner.parakeetFolder)
            case .whisper:
                for size in WhisperSize.allCases {
                    if let folder = ModelRunner.whisperFolder(size) { try? FileManager.default.removeItem(at: folder) }
                }
            }
            refresh()
        }
    }

    func setWhisperSize(_ size: WhisperSize) {
        guard size != WhisperSize.current else { return }
        UserDefaults.standard.set(size.rawValue, forKey: Prefs.whisperSize)
        Task { await runner.unload(.whisper) }
        refresh()
    }

    // MARK: Use

    /// Loads the model into memory ahead of time (at launch, and when the key goes down).
    func warm(_ model: LocalModel) {
        guard isInstalled(model) else { return }
        let size = WhisperSize.current
        Task.detached(priority: .utility) { [runner] in
            switch model {
            case .parakeet: try? await runner.loadParakeet()
            case .whisper: try? await runner.loadWhisper(size)
            }
        }
    }

    func transcribe(_ model: LocalModel, audio: URL, languages: [String], vocabulary: [String]) async throws -> String {
        switch model {
        case .parakeet: return try await runner.parakeet(audio, hint: ModelRunner.parakeetHint(languages))
        case .whisper:
            return try await runner.whisper(audio, size: WhisperSize.current, languages: languages, vocabulary: vocabulary)
        }
    }

    private func set(_ model: LocalModel, _ state: State) {
        if model == .parakeet { parakeet = state } else { whisper = state }
    }

    private static func readable(_ error: Error) -> String {
        let e = error as NSError
        if e.domain == NSURLErrorDomain { return "Couldn't download. Check your connection and try again." }
        return "Couldn't set up the model. Try again."
    }
}

/// Holds the loaded models off the main thread.
actor ModelRunner {
    private var asr: AsrManager?
    private var kit: WhisperKit?
    private var kitSize: WhisperSize?

    // MARK: Where models live

    /// FluidAudio's own place in Application Support.
    static var parakeetFolder: URL { AsrModels.defaultCacheDirectory(for: .v3) }
    static var parakeetOnDisk: Bool { AsrModels.modelsExist(at: parakeetFolder, version: .v3) }

    /// ~/Library/Application Support/Sotto/Models
    static var whisperBase: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sotto/Models", isDirectory: true)
    }

    static func whisperFolder(_ size: WhisperSize) -> URL? {
        let folder = whisperBase.appendingPathComponent("models/argmaxinc/whisperkit-coreml/\(size.variant)")
        let needed = ["AudioEncoder.mlmodelc", "TextDecoder.mlmodelc", "MelSpectrogram.mlmodelc"]
        let fm = FileManager.default
        return needed.allSatisfy { fm.fileExists(atPath: folder.appendingPathComponent($0).path) } ? folder : nil
    }

    // MARK: Parakeet (NVIDIA, through FluidAudio)

    func downloadParakeet(progress: @escaping @Sendable (Double, Bool) -> Void) async throws {
        let models = try await AsrModels.downloadAndLoad(version: .v3) { p in
            if case .compiling = p.phase { progress(1, true) } else { progress(p.fractionCompleted, false) }
        }
        try Task.checkCancellation()
        let manager = AsrManager(config: .default)
        try await manager.loadModels(models)
        asr = manager
    }

    func loadParakeet() async throws {
        guard asr == nil else { return }
        let models = try await AsrModels.load(from: Self.parakeetFolder, version: .v3)
        let manager = AsrManager(config: .default)
        try await manager.loadModels(models)
        asr = manager
    }

    func parakeet(_ audio: URL, hint: Language?) async throws -> String {
        try await loadParakeet()
        guard let asr else { throw CocoaError(.featureUnsupported) }
        var state = TdtDecoderState.make(decoderLayers: await asr.decoderLayerCount)
        return try await asr.transcribe(audio, decoderState: &state, language: hint).text
    }

    /// Downloaded models need Apple silicon.
    nonisolated static var runsHere: Bool { SystemInfo.isAppleSilicon }

    nonisolated static func parakeetKnows(_ codes: [String]) -> Bool {
        codes.allSatisfy { Language(rawValue: $0) != nil }
    }

    /// Parakeet guesses among its own 25 languages and can't be told a list,
    /// but it can keep to one alphabet, which stops Latin turning Cyrillic and
    /// back. Only when all your languages it knows share one.
    nonisolated static func parakeetHint(_ codes: [String]) -> Language? {
        let known = codes.compactMap(Language.init(rawValue:))
        guard let first = known.first, known.allSatisfy({ $0.script == first.script }) else { return nil }
        return first
    }

    // MARK: Whisper (OpenAI, through WhisperKit)

    func downloadWhisper(_ size: WhisperSize, progress: @escaping @Sendable (Double) -> Void) async throws {
        try FileManager.default.createDirectory(at: Self.whisperBase, withIntermediateDirectories: true)
        _ = try await WhisperKit.download(variant: size.variant, downloadBase: Self.whisperBase) { p in
            progress(p.fractionCompleted)
        }
        try Task.checkCancellation()
    }

    func loadWhisper(_ size: WhisperSize) async throws {
        if kit != nil, kitSize == size { return }
        guard let folder = Self.whisperFolder(size) else { throw CocoaError(.fileNoSuchFile) }
        kit = try await WhisperKit(WhisperKitConfig(modelFolder: folder.path, verbose: false, logLevel: .error,
                                                    prewarm: true, load: true, download: false))
        kitSize = size
    }

    /// One language: that one. Several: Whisper guesses, and if it heard a
    /// language you don't speak, it goes again in each of yours and keeps the
    /// most confident result.
    func whisper(_ audio: URL, size: WhisperSize, languages: [String], vocabulary: [String]) async throws -> String {
        try await loadWhisper(size)
        guard let kit else { throw CocoaError(.featureUnsupported) }
        let yours = languages.filter { Constants.languageCodes.contains($0) }

        func run(_ code: String?) async throws -> (text: String, language: String, confidence: Float) {
            var options = DecodingOptions(language: code, detectLanguage: code == nil,
                                          skipSpecialTokens: true, withoutTimestamps: true)
            // Your Dictionary words, as a hint for spelling.
            if !vocabulary.isEmpty, let tokenizer = kit.tokenizer {
                options.promptTokens = tokenizer.encode(text: " " + vocabulary.prefix(60).joined(separator: ", "))
                    .filter { $0 < tokenizer.specialTokens.specialTokenBegin }
            }
            let results = try await kit.transcribe(audioPath: audio.path, decodeOptions: options)
            let scores = results.flatMap(\.segments).map(\.avgLogprob)
            return (results.map(\.text).joined(separator: " "), results.first?.language ?? code ?? "",
                    scores.isEmpty ? -10 : scores.reduce(0, +) / Float(scores.count))
        }

        if yours.count <= 1 { return try await run(yours.first).text }
        let first = try await run(nil)
        if yours.contains(first.language) { return first.text }
        var best: (text: String, language: String, confidence: Float)?
        for code in yours {
            let attempt = try await run(code)
            if best == nil || attempt.confidence > best!.confidence { best = attempt }
        }
        return best?.text ?? first.text
    }

    func unload(_ model: LocalModel) {
        switch model {
        case .parakeet: asr = nil
        case .whisper: kit = nil; kitSize = nil
        }
    }
}
