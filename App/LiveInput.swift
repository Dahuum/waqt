import AVFoundation
import SherpaOnnx

/// One input tap feeds both the private draft and the recognizer. Model calls
/// run on a separate queue. A slow decode can skip an update, never audio.
final class LiveInput {
    enum Event {
        case hypothesis(String)
        case meter(TimeInterval, Float)
        case failed
    }

    private let engine = AVAudioEngine()
    private let writer = DispatchQueue(label: "Awdah.live.capture", qos: .userInitiated)
    private let decoder = DispatchQueue(label: "Awdah.live.decode", qos: .userInitiated)
    private let available = DispatchSemaphore(value: 1)
    private let report: (Event) -> Void
    private let model: String
    private let vocabulary: String
    // Only decoder touches this instance.
    private var recognizer: SherpaOnnxOfflineRecognizer?
    // Only writer mutates the following after start.
    private var file: AVAudioFile?
    private var samples = [Float]()
    private var frames = 0
    private var lastDecode = 0
    private var lastMeter = 0
    private var lastSpeech = 0
    private var generation = 0
    private var accepting = true

    init(report: @escaping (Event) -> Void) throws {
        guard let model = Bundle.main.path(forResource: "QuranASR", ofType: "onnx"),
              let vocabulary = Bundle.main.path(forResource: "QuranTokens", ofType: "txt")
        else { throw CocoaError(.fileReadNoSuchFile) }
        self.model = model
        self.vocabulary = vocabulary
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
            guard let buffer = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: AVAudioFrameCount(chunk.count)),
                  let output = buffer.floatChannelData?[0] else { fail(); return }
            buffer.frameLength = buffer.frameCapacity
            chunk.withUnsafeBufferPointer { output.update(from: $0.baseAddress!, count: chunk.count) }
            do { try file.write(from: buffer) } catch { fail(); return }
        }
        frames += chunk.count
        let rms = sqrt(chunk.reduce(Float(0)) { $0 + $1 * $1 } / Float(chunk.count))
        if rms > 0.002 { lastSpeech = frames }
        if frames - lastMeter >= rate / 12 {
            lastMeter = frames
            report(.meter(Double(frames) / Double(rate), min(1, sqrt(rms) * 3)))
        }
        samples.append(contentsOf: chunk)
        if samples.count > rate * 6 + rate / 2 { samples.removeFirst(samples.count - rate * 6) }
        guard samples.count >= rate / 2, frames - lastDecode >= rate * 32 / 100,
              lastSpeech > 0, frames - lastSpeech < rate,
              available.wait(timeout: .now()) == .success else { return }
        lastDecode = frames
        let window = Array(samples.suffix(rate * 6))
        let stamp = generation
        decoder.async { [weak self] in
            guard let self else { return }
            defer { self.available.signal() }
            let text = autoreleasepool { self.transcribe(window, rate: rate) }
            self.writer.async { [weak self] in
                guard let self, self.accepting, self.generation == stamp else { return }
                self.report(.hypothesis(text))
            }
        }
    }

    private func transcribe(_ window: [Float], rate: Int) -> String {
        if recognizer == nil {
            let ctc = sherpaOnnxOfflineZipformerCtcModelConfig(model: model)
            let settings = sherpaOnnxOfflineModelConfig(tokens: vocabulary, numThreads: 2, zipformerCtc: ctc)
            var config = sherpaOnnxOfflineRecognizerConfig(
                featConfig: sherpaOnnxFeatureConfig(), modelConfig: settings)
            recognizer = SherpaOnnxOfflineRecognizer(config: &config)
        }
        return recognizer?.decode(samples: window, sampleRate: rate).text ?? ""
    }

    func resetWindow() {
        writer.sync {
            generation += 1
            samples.removeAll(keepingCapacity: true)
            lastSpeech = 0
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
