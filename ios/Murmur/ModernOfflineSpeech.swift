import Foundation
import AVFoundation
import Speech
#if DEBUG
import OSLog
#endif

@available(iOS 26.0, *)
enum ModernOfflineSpeech {
    enum Failure: LocalizedError {
        case unsupported, assetsMissing, noAvailableFormat, noText
        var errorDescription: String? {
            switch self {
            case .unsupported: return "Apple's offline dictation is not supported for this language or device."
            case .assetsMissing: return "Offline language assets are unavailable. Use Reprocess saved audio to prepare them."
            case .noAvailableFormat: return "Apple's offline speech model has no available audio format. Language assets or device support may be missing."
            case .noText: return "No speech was recognized by the offline model."
            }
        }
    }

    #if DEBUG
    // Never record text, vocabulary, audio bytes, or filenames. Persistent QA
    // metadata exists only for an explicitly launched synthetic simulator test.
    private static func diagnostic(_ stage: String, fields: [String: String]) {
        var record = fields
        record["stage"] = stage
        guard let data = try? JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]),
              let line = String(data: data, encoding: .utf8) else { return }
        Logger(subsystem: "xyz.zyralabs.murmur", category: "OfflineSpeech").notice("\(line, privacy: .public)")
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["MURMUR_SYNTHETIC_QA"] == "1" {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("murmur-synthetic-format.jsonl")
            var bytes = (try? Data(contentsOf: file)) ?? Data()
            bytes.append(data)
            bytes.append(0x0a)
            try? bytes.write(to: file, options: .atomic)
        }
        #endif
    }

    private static func formatFields(_ prefix: String, _ format: AVAudioFormat) -> [String: String] {
        ["\(prefix)Rate": String(format.sampleRate),
         "\(prefix)Channels": String(format.channelCount),
         "\(prefix)PCM": String(format.commonFormat.rawValue),
         "\(prefix)Interleaved": String(format.isInterleaved)]
    }
    #endif

    // Only Apple-managed language assets can be fetched. Audio is submitted solely
    // to the local DictationTranscriber, which has no server transcription mode.
    static func transcribe(url: URL, locale: Locale, vocabulary: [String], allowAssetDownload: Bool) async throws -> String {
        guard let supported = await DictationTranscriber.supportedLocale(equivalentTo: locale) else {
            #if DEBUG
            diagnostic("unsupportedLocale", fields: ["requestedLocale": locale.identifier])
            #endif
            throw Failure.unsupported
        }
        let module = DictationTranscriber(locale: supported, preset: .longDictation)
        let status = await AssetInventory.status(forModules: [module])
        #if DEBUG
        diagnostic("initialAssetStatus", fields: ["requestedLocale": locale.identifier,
                   "resolvedLocale": supported.identifier, "assetStatus": String(describing: status)])
        #endif
        guard status != .unsupported else { throw Failure.unsupported }
        if status != .installed {
            guard allowAssetDownload else { throw Failure.assetsMissing }
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
                try await request.downloadAndInstall()
            }
            let refreshed = await AssetInventory.status(forModules: [module])
            #if DEBUG
            diagnostic("refreshedAssetStatus", fields: ["resolvedLocale": supported.identifier,
                       "assetStatus": String(describing: refreshed)])
            #endif
            guard refreshed == .installed else { throw Failure.assetsMissing }
        }
        try Task.checkCancellation()
        let source = try AVAudioFile(forReading: url)
        let negotiated = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module], considering: source.processingFormat)
        #if DEBUG
        var formats = formatFields("source", source.processingFormat)
        formats["resolvedLocale"] = supported.identifier
        if let negotiated { formats.merge(formatFields("negotiated", negotiated)) { _, new in new } }
        else { formats["negotiated"] = "nil" }
        diagnostic("formatNegotiation", fields: formats)
        #endif
        guard let negotiated else { throw Failure.noAvailableFormat }
        try Task.checkCancellation()

        let file: AVAudioFile
        var scratchDirectory: URL?
        defer {
            if let scratchDirectory { try? FileManager.default.removeItem(at: scratchDirectory) }
        }
        if source.processingFormat == negotiated {
            file = source
            #if DEBUG
            diagnostic("formatReady", fields: ["converted": "false"])
            #endif
        } else {
            let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("murmur-convert-" + UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false)
            scratchDirectory = scratch
            let converted = scratch.appendingPathComponent("analysis.caf")
            try OfflineAudioConversion.writeCopy(from: source, to: converted, format: negotiated)
            file = try OfflineAudioConversion.openVerifiedCopy(converted, format: negotiated)
            #if DEBUG
            var convertedFields = formatFields("converted", file.processingFormat)
            convertedFields["converted"] = "true"
            convertedFields["frames"] = String(file.length)
            diagnostic("formatReady", fields: convertedFields)
            #endif
        }
        try Task.checkCancellation()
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
