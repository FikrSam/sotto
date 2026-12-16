import AVFoundation
import Foundation
import FoundationModels
import Speech

/// Apple's on-device speech model (macOS 26+). Free, private, offline.
enum OnDevice {
    enum ModelState: Equatable {
        case unsupported // older macOS, or this language isn't offered
        case missing     // supported, needs a one-time download
        case downloading
        case installed
    }

    static var isSupported: Bool {
        if #available(macOS 26, *) { return true }
        return false
    }

    private static func wantedLocale(_ language: String) -> Locale {
        language == "auto" ? Locale.current : Locale(identifier: language)
    }

    static func modelState(language: String) async -> ModelState {
        guard #available(macOS 26, *) else { return .unsupported }
        guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: wantedLocale(language)) else {
            return .unsupported
        }
        switch await AssetInventory.status(forModules: [transcriber(locale)]) {
        case .installed: return .installed
        case .downloading: return .downloading
        case .supported: return .missing
        default: return .unsupported
        }
    }

    /// Downloads Apple's speech model for this language (system-managed, shared between apps).
    static func download(language: String) async throws {
        guard #available(macOS 26, *) else { throw EngineError("Needs macOS 26 or later") }
        guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: wantedLocale(language)) else {
            throw EngineError("Language not available on this Mac")
        }
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber(locale)]) {
            try await request.downloadAndInstall()
        }
    }

    static func transcribe(_ audio: URL, language: String, vocabulary: [String]) async throws -> String {
        guard #available(macOS 26, *) else { throw EngineError("On-device needs macOS 26 or later") }
        guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: wantedLocale(language)) else {
            throw EngineError("Language not available on this Mac")
        }
        let module = transcriber(locale)
        guard await AssetInventory.status(forModules: [module]) == .installed else {
            throw EngineError("Download the speech model first")
        }

        let context = AnalysisContext()
        if !vocabulary.isEmpty { context.contextualStrings[.general] = vocabulary }

        // Read results while the file is analysed; the stream ends with the file.
        // The dictation model often never marks its last result final, even
        // after the file ends, so keep the latest in-progress text as well.
        let collector = Task {
            var finals = ""
            var pending = ""
            for try await result in module.results {
                let text = String(result.text.characters)
                if result.isFinal {
                    finals += text
                    pending = ""
                } else {
                    pending = text
                }
            }
            return finals + pending
        }
        let file = try AVAudioFile(forReading: audio)
        let analyzer = try await SpeechAnalyzer(inputAudioFile: file, modules: [module],
                                                analysisContext: context, finishAfterFile: true)
        let text = try await collector.value
        withExtendedLifetime(analyzer) {}
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @available(macOS 26, *)
    private static func transcriber(_ locale: Locale) -> DictationTranscriber {
        // Short-form dictation with punctuation.
        DictationTranscriber(locale: locale, contentHints: [.shortForm], transcriptionOptions: [.punctuation],
                             reportingOptions: [], attributeOptions: [])
    }
}

/// Apple Intelligence's on-device model, used for Polish when no cloud model is.
enum OnDevicePolish {
    static var isAvailable: Bool {
        guard #available(macOS 26, *) else { return false }
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    private static let lock = NSLock()
    private static var warm: (system: String, session: AnyObject)?

    /// Loads the model with these instructions while you're still talking,
    /// so clean-up starts the moment you let go.
    static func prepare(system: String) {
        guard #available(macOS 26, *), isAvailable else { return }
        let session = makeSession(system)
        session.prewarm(promptPrefix: nil)
        lock.lock(); warm = (system, session); lock.unlock()
    }

    static func respond(system: String, user: String) async throws -> String {
        guard #available(macOS 26, *) else { throw EngineError("Needs macOS 26 or later") }
        let session = takeWarm(system) as? LanguageModelSession ?? makeSession(system)
        let response = try await session.respond(to: user, options: GenerationOptions(temperature: 0.2))
        return response.content
    }

    /// The prepared session, if it was prepared with these instructions.
    private static func takeWarm(_ system: String) -> AnyObject? {
        lock.lock(); defer { lock.unlock() }
        let ready = warm?.system == system ? warm?.session : nil
        warm = nil
        return ready
    }

    @available(macOS 26, *)
    private static func makeSession(_ system: String) -> LanguageModelSession {
        // Permissive guardrails: rewriting the user's own words is a transformation, not generation.
        let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
        return LanguageModelSession(model: model, instructions: system)
    }
}

/// Optional live words in the pill (Settings → Show words while speaking).
/// Streams the recorder's audio into the on-device model while you talk.
/// Display only: the pasted text still comes from the full transcription.
@available(macOS 26, *)
final class LiveTranscriber {
    private var continuation: AsyncStream<AnalyzerInput>.Continuation?
    private var analyzer: SpeechAnalyzer?
    private var reader: Task<Void, Never>?

    /// Returns nil if the model or language isn't available.
    static func start(language: String, onText: @escaping @MainActor (String) -> Void) async -> LiveTranscriber? {
        let wanted = language == "auto" ? Locale.current : Locale(identifier: language)
        guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: wanted) else { return nil }
        let module = DictationTranscriber(locale: locale, contentHints: [.shortForm], transcriptionOptions: [.punctuation],
                                          reportingOptions: [.volatileResults], attributeOptions: [])
        guard await AssetInventory.status(forModules: [module]) == .installed else { return nil }

        let live = LiveTranscriber()
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        live.continuation = continuation
        live.reader = Task {
            var finals = ""
            do {
                for try await result in module.results {
                    let text = String(result.text.characters)
                    if result.isFinal { finals += text }
                    let shown = result.isFinal ? finals : finals + text
                    await onText(shown.trimmingCharacters(in: .whitespaces))
                }
            } catch {}
        }
        let analyzer = SpeechAnalyzer(modules: [module])
        live.analyzer = analyzer
        do { try await analyzer.start(inputSequence: stream) } catch { return nil }
        return live
    }

    /// Called from the audio thread.
    func feed(_ buffer: AVAudioPCMBuffer) {
        continuation?.yield(AnalyzerInput(buffer: buffer))
    }

    func stop() {
        continuation?.finish()
        continuation = nil
        let analyzer = analyzer
        let reader = reader
        Task {
            await analyzer?.cancelAndFinishNow()
            reader?.cancel()
        }
    }
}

/// Hands audio to the live transcriber, holding chunks until it's ready so
/// the first words aren't lost while it starts. Thread-safe.
final class LiveFeed {
    private let lock = NSLock()
    private var sink: ((AVAudioPCMBuffer) -> Void)?
    private var pending: [AVAudioPCMBuffer] = []

    func push(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        if let sink {
            lock.unlock()
            sink(buffer)
        } else {
            pending.append(buffer)
            lock.unlock()
        }
    }

    func attach(_ newSink: @escaping (AVAudioPCMBuffer) -> Void) {
        lock.lock()
        sink = newSink
        let backlog = pending
        pending.removeAll()
        lock.unlock()
        backlog.forEach(newSink)
    }
}
