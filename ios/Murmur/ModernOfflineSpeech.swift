import Foundation
import AVFoundation
import Speech

@available(iOS 26.0, *)
enum ModernOfflineSpeech {
    enum Failure: LocalizedError {
        case unsupported, assetsMissing, noText
        var errorDescription: String? {
            switch self {
            case .unsupported: return "Apple's offline dictation is not supported for this language or device."
            case .assetsMissing: return "Offline language assets are unavailable. Use Reprocess saved audio to prepare them."
            case .noText: return "No speech was recognized by the offline model."
            }
        }
    }

    // Only Apple-managed language assets can be fetched. Audio is submitted solely
    // to the local DictationTranscriber, which has no server transcription mode.
    static func transcribe(url: URL, locale: Locale, vocabulary: [String], allowAssetDownload: Bool) async throws -> String {
        guard let supported = await DictationTranscriber.supportedLocale(equivalentTo: locale) else {
            throw Failure.unsupported
        }
        let module = DictationTranscriber(locale: supported, preset: .longDictation)
        let status = await AssetInventory.status(forModules: [module])
        guard status != .unsupported else { throw Failure.unsupported }
        if status != .installed {
            guard allowAssetDownload else { throw Failure.assetsMissing }
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
                try await request.downloadAndInstall()
            }
            guard await AssetInventory.status(forModules: [module]) == .installed else { throw Failure.assetsMissing }
        }
        try Task.checkCancellation()
        let file = try AVAudioFile(forReading: url)
        let context = AnalysisContext()
        context.contextualStrings = [.general: vocabulary]
        let analyzer = try await SpeechAnalyzer(inputAudioFile: file, modules: [module], analysisContext: context, finishAfterFile: true)
        return try await withTaskCancellationHandler {
            do {
                var fragments: [String] = []
                for try await result in module.results {
                    try Task.checkCancellation()
                    if result.isFinal { fragments.append(String(result.text.characters)) }
                }
                let text = fragments.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { throw Failure.noText }
                return text
            } catch {
                await analyzer.cancelAndFinishNow()
                throw error
            }
        } onCancel: {
            Task { await analyzer.cancelAndFinishNow() }
        }
    }
}
