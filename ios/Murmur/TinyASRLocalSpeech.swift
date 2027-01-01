import Foundation

enum TinyASRLocalSpeech {
    static func supports(_ locale: String) -> Bool {
        Locale(identifier:locale).language.languageCode?.identifier == "en"
    }
    private static var model: URL? { Bundle.main.url(forResource:"english",withExtension:"tzf") }
    private static var vad: URL? { Bundle.main.url(forResource:"silero_vad",withExtension:"onnx") }
    static var available: Bool { model != nil && vad != nil }
    enum Failure: LocalizedError {
        case assetsMissing
        var errorDescription: String? { "Bundled local English speech assets are missing. Audio retained." }
    }
    private actor SerialInference {
        func run(url:URL, model:URL, vad:URL) throws -> String {
            try Task.checkCancellation()
            // A single worker prevents overlap when a cancelled native call is still returning.
            let value=try MurmurTinyASRBridge.transcribe(audio:url,model:model,vad:vad,cancelled:{Task<Never,Never>.isCancelled})
            try Task.checkCancellation()
            return value
        }
    }
    private static let serial=SerialInference()
    static func transcribe(url:URL) async throws -> String {
        guard let model,let vad else { throw Failure.assetsMissing }
        let worker=Task.detached(priority:.userInitiated){
            try await serial.run(url:url,model:model,vad:vad)
        }
        return try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
    }
}
