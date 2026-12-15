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

    static func respond(system: String, user: String) async throws -> String {
        guard #available(macOS 26, *) else { throw EngineError("Needs macOS 26 or later") }
        // Permissive guardrails: rewriting the user's own words is a transformation, not generation.
        let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
        let session = LanguageModelSession(model: model, instructions: system)
        let response = try await session.respond(to: user, options: GenerationOptions(temperature: 0.2))
        return response.content
    }
}
