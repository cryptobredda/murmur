import Foundation
#if canImport(AVFoundation)
import AVFoundation

enum OfflineAudioConversion {
    enum Failure: LocalizedError {
        case unsupportedFormat, conversionStalled, noSamples, mismatchedOutput
        var errorDescription: String? {
            switch self {
            case .unsupportedFormat: return "Offline audio format conversion is unavailable."
            case .conversionStalled: return "Offline audio conversion did not make progress."
            case .noSamples: return "Offline audio conversion produced no samples."
            case .mismatchedOutput: return "Offline audio conversion returned an unexpected format."
            }
        }
    }

    // Convert in bounded chunks. Only callers' uniquely allocated scratch files
    // can be written; the original recording is opened for reading.
    static func writeCopy(from source: AVAudioFile, to destination: URL, format: AVAudioFormat) throws {
        guard source.length > 0, !FileManager.default.fileExists(atPath: destination.path),
              source.processingFormat.sampleRate.isFinite, source.processingFormat.sampleRate > 0,
              format.sampleRate.isFinite, format.sampleRate > 0,
              let converter = AVAudioConverter(from: source.processingFormat, to: format),
              let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else {
            throw Failure.unsupportedFormat
        }
        source.framePosition = 0
        let file = try AVAudioFile(forWriting: destination, settings: format.settings,
                                   commonFormat: format.commonFormat, interleaved: format.isInterleaved)
        var framesWritten: AVAudioFramePosition = 0
        var emptyIterations = 0
        var readError: Error?
        while true {
            try Task.checkCancellation()
            output.frameLength = 0
            var conversionError: NSError?
            let status = converter.convert(to: output, error: &conversionError) { requested, inputStatus in
                if readError != nil || source.framePosition >= source.length {
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                let capacity = AVAudioFrameCount(min(UInt32(4096), requested))
                guard capacity > 0, let input = AVAudioPCMBuffer(pcmFormat: source.processingFormat, frameCapacity: capacity) else {
                    readError = Failure.unsupportedFormat
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                do {
                    try source.read(into: input, frameCount: capacity)
                    inputStatus.pointee = input.frameLength > 0 ? .haveData : .endOfStream
                    return input.frameLength > 0 ? input : nil
                } catch {
                    readError = error
                    inputStatus.pointee = .endOfStream
                    return nil
                }
            }
            if let readError { throw readError }
            if let conversionError { throw conversionError }
            if status == .error { throw Failure.unsupportedFormat }
            if output.frameLength > 0 {
                try file.write(from: output)
                framesWritten += AVAudioFramePosition(output.frameLength)
                emptyIterations = 0
            } else {
                emptyIterations += 1
            }
            if status == .endOfStream { break }
            if emptyIterations > 4 { throw Failure.conversionStalled }
        }
        guard framesWritten > 0 else { throw Failure.noSamples }
    }

    static func openVerifiedCopy(_ url: URL, format: AVAudioFormat) throws -> AVAudioFile {
        let file = try AVAudioFile(forReading: url, commonFormat: format.commonFormat, interleaved: format.isInterleaved)
        guard file.length > 0, file.processingFormat == format else { throw Failure.mismatchedOutput }
        return file
    }
}
#endif
