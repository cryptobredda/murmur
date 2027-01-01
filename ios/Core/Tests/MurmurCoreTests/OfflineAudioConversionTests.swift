#if canImport(AVFoundation)
import Foundation
import AVFoundation
import XCTest
@testable import MurmurCore

final class OfflineAudioConversionTests: XCTestCase {
    func testResamplingMaintainsOriginalAndProducesExpectedFormat() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("source.wav")
        let copyURL = directory.appendingPathComponent("analysis.caf")
        let original = try XCTUnwrap(AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true))
        let negotiated = try XCTUnwrap(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48000, channels: 1, interleaved: false))
        do {
            let file = try AVAudioFile(forWriting: sourceURL, settings: original.settings, commonFormat: original.commonFormat, interleaved: original.isInterleaved)
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: original, frameCapacity: 16000))
            buffer.frameLength = 16000
            let samples = try XCTUnwrap(buffer.int16ChannelData)[0]
            for i in 0..<16000 { samples[i] = Int16(6000 * sin(2 * Double.pi * 440 * Double(i) / 16000)) }
            try file.write(from: buffer)
        }
        let before = try Data(contentsOf: sourceURL)
        let input = try AVAudioFile(forReading: sourceURL)
        try OfflineAudioConversion.writeCopy(from: input, to: copyURL, format: negotiated)
        let output = try OfflineAudioConversion.openVerifiedCopy(copyURL, format: negotiated)
        XCTAssertEqual(output.processingFormat, negotiated)
        XCTAssertLessThanOrEqual(abs(output.length - 48000), 1024)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: negotiated, frameCapacity: 4096))
        try output.read(into: buffer)
        let samples = try XCTUnwrap(buffer.floatChannelData)[0]
        XCTAssertGreaterThan((0..<Int(buffer.frameLength)).map { abs(samples[$0]) }.max() ?? 0, 0.05)
        XCTAssertEqual(try Data(contentsOf: sourceURL), before)
        let savedCopy = try Data(contentsOf: copyURL)
        XCTAssertThrowsError(try OfflineAudioConversion.writeCopy(from: input, to: copyURL, format: negotiated))
        XCTAssertEqual(try Data(contentsOf: copyURL), savedCopy)
        XCTAssertEqual(try Data(contentsOf: sourceURL), before)
    }
}
#endif
