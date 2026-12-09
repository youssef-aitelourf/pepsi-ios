import XCTest
@testable import Pepsi

final class PepsiMobileTests: XCTestCase {
    func testWAVEncoderProducesValidRIFFHeader() {
        let pcm = Data(repeating: 0x01, count: 3200)
        let wav = WAVEncoder.encodePCM16Mono(pcmData: pcm, sampleRate: 16_000)
        XCTAssertEqual(wav.count, 44 + 3200)
        XCTAssertEqual(String(data: wav.subdata(in: 0..<4), encoding: .ascii), "RIFF")
        XCTAssertEqual(String(data: wav.subdata(in: 8..<12), encoding: .ascii), "WAVE")
        XCTAssertEqual(String(data: wav.subdata(in: 36..<40), encoding: .ascii), "data")
    }

    func testSpeechActivityMonitorContainsSpeechGate() {
        let silent = Data(repeating: 0, count: 12_800)
        XCTAssertFalse(SpeechActivityMonitor.containsSpeech(inPCM16: silent))

        let tooShort = Data(repeating: 0x20, count: 1_000)
        XCTAssertFalse(SpeechActivityMonitor.containsSpeech(inPCM16: tooShort))

        var samples = [Int16]()
        samples.reserveCapacity(6400)
        for i in 0..<6400 {
            let v = sin(2.0 * Double.pi * 440.0 * Double(i) / 16_000.0) * 6000.0
            samples.append(Int16(v))
        }
        let voiced = samples.withUnsafeBufferPointer { Data(buffer: $0) }
        XCTAssertTrue(SpeechActivityMonitor.containsSpeech(inPCM16: voiced))
    }

    func testSpeechActivityMonitorHandsFreeDecisions() {
        var monitor = SpeechActivityMonitor()
        let t0 = Date(timeIntervalSince1970: 1000)
        monitor.reset(at: t0)

        monitor.ingest(level: 0.05, at: t0.addingTimeInterval(2.0))
        XCTAssertEqual(monitor.evaluate(at: t0.addingTimeInterval(2.0)), .continueRecording)
        XCTAssertEqual(monitor.evaluate(at: t0.addingTimeInterval(6.5)), .autoCancelNoSpeech)

        monitor.reset(at: t0)
        monitor.ingest(level: 0.60, at: t0.addingTimeInterval(0.5))
        XCTAssertEqual(monitor.evaluate(at: t0.addingTimeInterval(1.0)), .continueRecording)
        XCTAssertEqual(monitor.evaluate(at: t0.addingTimeInterval(2.5)), .autoStopWithSpeech)
    }

    @MainActor
    func testPepsiClientURLNormalizationAndSessionReset() {
        let client = PepsiClient.shared
        let prev = client.serverURL
        defer { client.serverURL = prev }

        client.serverURL = "https://pepsi.contabo.youssef-aitelourf.com/"
        XCTAssertEqual(client.baseHTTP, "https://pepsi.contabo.youssef-aitelourf.com")
        XCTAssertEqual(client.baseWS, "wss://pepsi.contabo.youssef-aitelourf.com")

        client.messages = [ChatMessage(role: .user, text: "Test")]
        client.startNewSession()
        XCTAssertTrue(client.currentTurnMessages.isEmpty)
        XCTAssertEqual(client.messages.count, 1)
    }
}
