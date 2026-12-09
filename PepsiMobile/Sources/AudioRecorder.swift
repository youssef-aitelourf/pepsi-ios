// TalkFlow-style iOS audio capture (16 kHz mono Int16 WAV + silence gating + clean AirPods resume)
// plus native iOS AVSpeechSynthesizer (French & English).
import AVFoundation
import Foundation

enum WAVEncoder {
    static func encodePCM16Mono(pcmData: Data, sampleRate: Int = 16_000) -> Data {
        let channels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let byteRate = UInt32(sampleRate) * UInt32(channels) * UInt32(bitsPerSample / 8)
        let blockAlign = channels * (bitsPerSample / 8)
        let dataSize = UInt32(pcmData.count)
        let chunkSize = 36 + dataSize

        var header = Data(capacity: 44 + pcmData.count)
        header.append(contentsOf: "RIFF".utf8)
        header.appendLE(chunkSize)
        header.append(contentsOf: "WAVE".utf8)
        header.append(contentsOf: "fmt ".utf8)
        header.appendLE(UInt32(16))
        header.appendLE(UInt16(1))
        header.appendLE(channels)
        header.appendLE(UInt32(sampleRate))
        header.appendLE(byteRate)
        header.appendLE(blockAlign)
        header.appendLE(bitsPerSample)
        header.append(contentsOf: "data".utf8)
        header.appendLE(dataSize)
        header.append(pcmData)
        return header
    }
}

private extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }
}

struct SpeechActivityMonitor: Sendable {
    enum Decision: Equatable, Sendable {
        case continueRecording
        case autoStopWithSpeech
        case autoCancelNoSpeech
    }

    let speechThreshold: Float = 0.24
    let silenceTimeoutAfterSpeech: TimeInterval = 1.8
    let initialSilenceTimeout: TimeInterval = 6.0

    private(set) var hasDetectedSpeech = false
    private var startedAt: Date?
    private var lastSpeechAt: Date?

    mutating func reset(at now: Date = Date()) {
        hasDetectedSpeech = false
        startedAt = now
        lastSpeechAt = nil
    }

    mutating func ingest(level: Float, at now: Date = Date()) {
        if startedAt == nil { startedAt = now }
        if level >= speechThreshold {
            hasDetectedSpeech = true
            lastSpeechAt = now
        }
    }

    func evaluate(at now: Date = Date()) -> Decision {
        guard let startedAt else { return .continueRecording }
        if hasDetectedSpeech {
            if let last = lastSpeechAt, now.timeIntervalSince(last) >= silenceTimeoutAfterSpeech {
                return .autoStopWithSpeech
            }
            return .continueRecording
        }
        if now.timeIntervalSince(startedAt) >= initialSilenceTimeout {
            return .autoCancelNoSpeech
        }
        return .continueRecording
    }

    static func containsSpeech(inPCM16 pcmData: Data, speechThreshold: Float = 0.014) -> Bool {
        let sampleCount = pcmData.count / MemoryLayout<Int16>.size
        guard sampleCount >= 1600 else { return false }
        return pcmData.withUnsafeBytes { raw in
            guard let ptr = raw.bindMemory(to: Int16.self).baseAddress else { return false }
            let win = 2560
            let step = 1280
            if sampleCount < win {
                return windowRMS(ptr, start: 0, count: sampleCount) >= speechThreshold
            }
            var s = 0
            while s + win <= sampleCount {
                if windowRMS(ptr, start: s, count: win) >= speechThreshold { return true }
                s += step
            }
            return false
        }
    }

    private static func windowRMS(_ ptr: UnsafePointer<Int16>, start: Int, count: Int) -> Float {
        let stride = max(1, count / 128)
        var sumSq: Float = 0
        var n = 0
        var i = start
        let end = start + count
        while i < end {
            let v = Float(ptr[i]) / 32768.0
            sumSq += v * v
            n += 1
            i += stride
        }
        return n > 0 ? sqrt(sumSq / Float(n)) : 0
    }
}

private final class PCMCaptureBox: @unchecked Sendable {
    private let lock = NSLock()
    private var pcm = Data()
    private var power: Float = 0

    func append(_ data: Data, power: Float) {
        lock.lock()
        pcm.append(data)
        self.power = power
        lock.unlock()
    }

    func latestPower() -> Float {
        lock.lock()
        let p = power
        lock.unlock()
        return p
    }

    func drain() -> Data {
        lock.lock()
        let d = pcm
        pcm = Data()
        power = 0
        lock.unlock()
        return d
    }
}

private final class ConverterHolder: @unchecked Sendable {
    var converter: AVAudioConverter?
    var inputFormat: AVAudioFormat?
}

private enum NonIsolatedAudioTap {
    nonisolated static func install(on inputNode: AVAudioInputNode, targetFormat: AVAudioFormat, box: PCMCaptureBox) {
        let holder = ConverterHolder()
        inputNode.installTap(onBus: 0, bufferSize: 4096, format: nil) { buffer, _ in
            let pwr = computePower(buffer: buffer)
            let fmt = buffer.format
            if holder.converter == nil || holder.inputFormat != fmt {
                holder.converter = AVAudioConverter(from: fmt, to: targetFormat)
                holder.inputFormat = fmt
            }
            guard let converter = holder.converter else { return }
            let ratio = targetFormat.sampleRate / max(1.0, fmt.sampleRate)
            let cap = max(1, AVAudioFrameCount(Double(buffer.frameLength) * ratio + 64))
            guard let outBuf = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: cap) else { return }
            var consumed = false
            var err: NSError?
            let st = converter.convert(to: outBuf, error: &err) { _, status in
                if consumed {
                    status.pointee = .noDataNow
                    return nil
                }
                consumed = true
                status.pointee = .haveData
                return buffer
            }
            guard err == nil, st != .error, outBuf.frameLength > 0, let ch = outBuf.int16ChannelData else { return }
            let bytes = Int(outBuf.frameLength) * MemoryLayout<Int16>.size
            box.append(Data(bytes: ch[0], count: bytes), power: pwr)
        }
    }

    nonisolated private static func computePower(buffer: AVAudioPCMBuffer) -> Float {
        let frames = Int(buffer.frameLength)
        guard frames > 0, let ch = buffer.floatChannelData else { return 0 }
        let samples = ch[0]
        let stride = max(1, frames / 256)
        var sumSq: Float = 0
        var n = 0
        var i = 0
        while i < frames {
            let s = samples[i]
            sumSq += s * s
            n += 1
            i += stride
        }
        guard n > 0 else { return 0 }
        let db = 20.0 * log10(max(sqrt(sumSq / Float(n)), 1e-6))
        return min(max((db + 55.0) / 55.0, 0), 1)
    }
}

@MainActor
final class IOSAudioRecorder {
    private var engine: AVAudioEngine?
    private var box: PCMCaptureBox?
    private var meteringTask: Task<Void, Never>?
    private var monitor = SpeechActivityMonitor()
    private var startedAt = Date()
    private var autoStopEnabled = true

    private(set) var isRecording = false
    var onPower: ((Float) -> Void)?
    var onAutoStop: ((Bool) -> Void)? // true = transcribe, false = cancel

    func requestPermission() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    func start(autoStop: Bool = true) throws {
        stopInternal(discard: true)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP, .allowBluetoothHFP])
        try session.setActive(true)

        let target = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!
        let eng = AVAudioEngine()
        let b = PCMCaptureBox()
        NonIsolatedAudioTap.install(on: eng.inputNode, targetFormat: target, box: b)
        eng.prepare()
        try eng.start()

        engine = eng
        box = b
        autoStopEnabled = autoStop
        startedAt = Date()
        monitor.reset(at: startedAt)
        isRecording = true
        startMetering()
    }

    func stop() -> (wav: Data, hasSpeech: Bool, duration: Double) {
        let pcm = stopInternal(discard: false)
        let duration = Double(pcm.count) / 32_000.0
        let hasSpeech = SpeechActivityMonitor.containsSpeech(inPCM16: pcm)
        let wav = hasSpeech ? WAVEncoder.encodePCM16Mono(pcmData: pcm) : Data()
        return (wav, hasSpeech, duration)
    }

    func cancel() {
        _ = stopInternal(discard: true)
    }

    private func startMetering() {
        meteringTask?.cancel()
        meteringTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 80_000_000)
                guard let self, self.isRecording, let box = self.box else { break }
                let now = Date()
                let pwr = box.latestPower()
                self.onPower?(pwr)
                if now.timeIntervalSince(self.startedAt) >= 45.0 {
                    self.onAutoStop?(true)
                    return
                }
                if self.autoStopEnabled {
                    self.monitor.ingest(level: pwr, at: now)
                    switch self.monitor.evaluate(at: now) {
                    case .continueRecording: break
                    case .autoStopWithSpeech: self.onAutoStop?(true); return
                    case .autoCancelNoSpeech: self.onAutoStop?(false); return
                    }
                }
            }
        }
    }

    @discardableResult
    private func stopInternal(discard: Bool) -> Data {
        meteringTask?.cancel()
        meteringTask = nil
        if let eng = engine {
            eng.inputNode.removeTap(onBus: 0)
            eng.stop()
        }
        engine = nil
        isRecording = false
        let pcm = box?.drain() ?? Data()
        box = nil
        onPower?(0)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return discard ? Data() : pcm
    }
}

@MainActor
final class IOSSpeaker: NSObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    var onSpeakingChanged: ((Bool) -> Void)?

    override init() {
        super.init()
        synth.delegate = self
    }

    func speak(_ text: String, lang: String? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        let u = AVSpeechUtterance(string: trimmed)
        u.voice = AVSpeechSynthesisVoice(language: lang == "en" ? "en-US" : "fr-FR")
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.04
        onSpeakingChanged?(true)
        synth.speak(u)
    }

    func stop() {
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        onSpeakingChanged?(false)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.onSpeakingChanged?(false)
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechSynthesizer) {
        Task { @MainActor [weak self] in self?.onSpeakingChanged?(false) }
    }
}
