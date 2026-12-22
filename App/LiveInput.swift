import Accelerate
import AVFoundation
import SherpaOnnx

/// One input tap feeds both the private draft and the recognizer. Model calls
/// run on a separate queue. A slow decode can skip an update, never audio.
final class LiveInput {
    enum Event {
        case hypothesis(RecitationResult, generation: Int)
        case meter(TimeInterval, Float)
        case failed
    }

    private let engine = AVAudioEngine()
    private let writer = DispatchQueue(label: "Awdah.live.capture", qos: .userInitiated)
    private static let decoder = DispatchQueue(label: "Awdah.live.decode", qos: .userInitiated)
    private let available = DispatchSemaphore(value: 1)
    private let report: (Event) -> Void
    // The model is immutable after loading and used only on the serial
    // decoder queue. Sessions never share samples or recognizer streams.
    private static let model = Bundle.main.path(forResource: "QuranASR", ofType: "onnx")
    private static let vocabulary = Bundle.main.path(forResource: "QuranTokens", ofType: "txt")
    private static let recognizer: SherpaOnnxOfflineRecognizer? = {
        guard let model, let vocabulary else { return nil }
        let ctc = sherpaOnnxOfflineZipformerCtcModelConfig(model: model)
        let settings = sherpaOnnxOfflineModelConfig(tokens: vocabulary, numThreads: 2, zipformerCtc: ctc)
        var config = sherpaOnnxOfflineRecognizerConfig(
            featConfig: sherpaOnnxFeatureConfig(), modelConfig: settings)
        return SherpaOnnxOfflineRecognizer(config: &config)
    }()

    static func prepareModel() {
        decoder.async { _ = Self.recognizer }
    }

    // Only writer mutates the following after start.
    private var file: AVAudioFile?
    private var scratch: AVAudioPCMBuffer?
    private var samples = [Float]()
    private var context = RecitationWindow()
    private var frames = 0
    private var lastDecode = 0
    private var lastMeter = 0
    private var lastSpeech = 0
    private var generation = 0
    private var accepting = true

    init(report: @escaping (Event) -> Void) throws {
        guard Self.model != nil, Self.vocabulary != nil else { throw CocoaError(.fileReadNoSuchFile) }
        self.report = report
    }

    func start(draft: URL?) throws {
        let node = engine.inputNode
        let format = node.outputFormat(forBus: 0)
        let rate = Int(format.sampleRate)
        guard rate >= 16000, format.channelCount > 0, format.commonFormat == .pcmFormatFloat32,
              !format.isInterleaved,
              let mono = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 1)
        else { throw CocoaError(.fileWriteUnknown) }
        if let draft {
            file = try AVAudioFile(forWriting: draft, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 1,
                AVSampleRateKey: format.sampleRate, AVEncoderBitRateKey: 64000
            ], commonFormat: .pcmFormatFloat32, interleaved: false)
        }
        node.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
            guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            let chunk = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
            self?.writer.async { [weak self] in self?.append(chunk, mono: mono, rate: rate) }
        }
        do {
            engine.prepare()
            try engine.start()
        } catch {
            stop()
            throw error
        }
    }

    private func append(_ chunk: [Float], mono: AVAudioFormat, rate: Int) {
        guard accepting else { return }
        if let file {
            let count = AVAudioFrameCount(chunk.count)
            if (scratch?.frameCapacity ?? 0) < count {
                scratch = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: count)
            }
            guard let buffer = scratch,
                  let output = buffer.floatChannelData?[0] else { fail(); return }
            buffer.frameLength = count
            chunk.withUnsafeBufferPointer { output.update(from: $0.baseAddress!, count: chunk.count) }
            do { try file.write(from: buffer) } catch { fail(); return }
        }
        frames += chunk.count
        var rms: Float = 0
        vDSP_rmsqv(chunk, 1, &rms, vDSP_Length(chunk.count))
        if rms > 0.002 { lastSpeech = frames }
        if frames - lastMeter >= rate / 12 {
            lastMeter = frames
            report(.meter(Double(frames) / Double(rate), min(1, sqrt(rms) * 3)))
        }
        samples.append(contentsOf: chunk)
        // Bound context and skip stale inference during silence. Leave a
        // short tail so the last word still gets a second observation.
        let capacity = rate * RecitationWindow.maximumSeconds
        if samples.count > capacity + rate / 2 { samples.removeFirst(samples.count - capacity) }
        guard samples.count >= rate * 4 / 10, frames - lastDecode >= rate * 24 / 100,
              lastSpeech > 0, frames - lastSpeech < rate * 65 / 100,
              available.wait(timeout: .now()) == .success else { return }
        lastDecode = frames
        let window = Array(samples.suffix(context.frames(rate: rate)))
        let windowStart = Double(frames - window.count) / Double(rate)
        let stamp = generation
        Self.decoder.async { [weak self] in
            guard let self else { return }
            defer { self.available.signal() }
            let result = autoreleasepool { () -> RecitationResult? in
                guard let decoded = Self.recognizer?.decode(samples: window, sampleRate: rate) else { return nil }
                return RecitationResult(decoded.text, timestamps: decoded.timestamps, windowStart: windowStart)
            }
            self.writer.async { [weak self] in
                guard let self, self.accepting, self.generation == stamp, let result else { return }
                self.report(.hypothesis(result, generation: stamp))
            }
        }
    }

    func observe(advanced: Bool, generation stamp: Int) {
        writer.async { [weak self] in
            guard let self, self.accepting, self.generation == stamp else { return }
            self.context.observe(advanced: advanced)
        }
    }

    func resetWindow() -> Int {
        writer.sync {
            generation += 1
            context = RecitationWindow()
            samples.removeAll(keepingCapacity: true)
            lastSpeech = 0
            return generation
        }
    }

    private func fail() {
        accepting = false
        report(.failed)
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        writer.sync {
            accepting = false
            file = nil
            samples.removeAll()
        }
    }
}
