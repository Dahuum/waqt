import AVFoundation
import SwiftUI
import UIKit

// Only the live waveform subscribes to these high-frequency changes.
@MainActor
final class LiveMeter: ObservableObject {
    @Published var sample: (seconds: TimeInterval, level: Float) = (0, 0)
}

@MainActor
final class PracticeAudio: ObservableObject {
    static let limit: TimeInterval = 600
    private let session = AVAudioSession.sharedInstance()
    private let files = VoiceFiles.local
    let liveMeter = LiveMeter()
    private var live: LiveInput?
    private var generation = 0
    private var sessionID = UUID()
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var task: Task<Void, Never>?
    private var timer: Task<Void, Never>?
    @Published private(set) var recording = false
    @Published private(set) var requesting = false
    @Published private(set) var playing: VoiceTake?
    @Published private(set) var paused = false
    @Published private(set) var seconds: TimeInterval = 0
    @Published private(set) var level: Float = 0
    @Published private(set) var permissionDenied = false
    @Published var issue: String?

    func requestRecording(in passage: Passage, save: Bool = true,
                          follow: ((RecitationResult) -> Bool)? = nil) {
        guard !requesting, !recording, playing == nil else { return }
        permissionDenied = false
        requesting = true
        task = Task { [weak self] in
            let allowed: Bool
            if #available(iOS 17, *) {
                allowed = await AVAudioApplication.requestRecordPermission()
            } else {
                allowed = await withCheckedContinuation { response in
                    AVAudioSession.sharedInstance().requestRecordPermission { response.resume(returning: $0) }
                }
            }
            guard let self, !Task.isCancelled else { return }
            // Allow a short interval for dismissal of the system permission dialog.
            // Going to the background or leaving the reader cancels this task.
            if allowed {
                for _ in 0..<10 {
                    guard UIApplication.shared.applicationState == .inactive else { break }
                    do { try await Task.sleep(nanoseconds: 80_000_000) } catch { return }
                }
            }
            guard !Task.isCancelled else { return }
            self.requesting = false
            guard allowed else {
                self.permissionDenied = true
                self.issue = "Allow microphone access in Settings to record. You can still practice without it."
                return
            }
            // The permission sheet may still be dismissing. Never start in the background.
            guard UIApplication.shared.applicationState == .active else { return }
            if let follow {
                self.startLive(passage, save: save, follow: follow)
            } else {
                self.start(passage)
            }
        }
    }

    func resetWindow() { generation = live?.resetWindow() ?? 0 }

    private func startLive(_ passage: Passage, save: Bool, follow: @escaping (RecitationResult) -> Bool) {
        let token = UUID()
        sessionID = token
        generation = 0
        var draft: URL?
        do {
            if save { draft = try files.newDraft(in: passage) }
            try session.setCategory(.record, mode: .measurement)
            try? session.setPreferredSampleRate(48000)
            try session.setActive(true)
            let capture = try LiveInput { [weak self] event in
                Task { @MainActor [weak self] in
                    guard let self, self.sessionID == token, self.recording else { return }
                    switch event {
                    case .hypothesis(let result, let stamp):
                        // A retry can happen while this result waits for the main actor.
                        guard stamp == self.generation else { return }
                        let advanced = follow(result)
                        self.live?.observe(advanced: advanced, generation: stamp)
                    case .meter(let elapsed, let power):
                        self.liveMeter.sample = (elapsed, power)
                        if elapsed >= Self.limit { self.stop() }
                    case .failed:
                        self.stop()
                        self.issue = "Live recitation stopped. Check storage and your microphone."
                    }
                }
            }
            try capture.start(draft: draft)
            live = capture
            recording = true
        } catch {
            if let draft { try? FileManager.default.removeItem(at: draft) }
            deactivate()
            issue = "Couldn’t start live recitation. Check your microphone, storage and any previous draft."
        }
    }

    private func start(_ passage: Passage) {
        var newFile: URL?
        do {
            let url = try files.newDraft(in: passage)
            newFile = url
            try session.setCategory(.record, mode: .default)
            try session.setActive(true)
            let input = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 64000
            ])
            input.isMeteringEnabled = true
            guard input.record(forDuration: Self.limit) else { throw CocoaError(.fileWriteUnknown) }
            recorder = input
            recording = true
            monitor()
        } catch {
            if let newFile { try? FileManager.default.removeItem(at: newFile) }
            deactivate()
            issue = "Couldn’t start recording. Check your microphone and available storage."
        }
    }

    func play(_ take: VoiceTake, in passage: Passage) {
        if let player, playing == take {
            if paused {
                do {
                    try session.setActive(true)
                    guard player.play() else { throw CocoaError(.fileReadUnknown) }
                    paused = false
                    monitor()
                } catch {
                    stop()
                    issue = "Couldn’t resume playback."
                }
            } else {
                timer?.cancel()
                player.pause()
                paused = true
                deactivate()
            }
            return
        }
        stop()
        do {
            let output = try AVAudioPlayer(contentsOf: files.url(for: take, in: passage))
            try session.setCategory(.playback, mode: .spokenAudio)
            try session.setActive(true)
            guard output.play() else { throw CocoaError(.fileReadCorruptFile) }
            player = output
            playing = take
            monitor()
        } catch {
            deactivate()
            issue = "Couldn’t play this attempt. Check your audio output or try recording again."
        }
    }

    func seek(to position: TimeInterval) {
        guard let player else { return }
        player.currentTime = min(max(position, 0), player.duration)
        seconds = player.currentTime
    }

    private func monitor() {
        timer?.cancel()
        timer = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 125_000_000) } catch { return }
                guard let self else { return }
                if let input = self.recorder, input.isRecording {
                    input.updateMeters()
                    self.level = max(0, min(1, (input.averagePower(forChannel: 0) + 55) / 55))
                    self.seconds = input.currentTime
                } else if let output = self.player, output.isPlaying {
                    self.seconds = output.currentTime
                } else {
                    self.stop()
                    return
                }
            }
        }
    }

    func stop() {
        task?.cancel()
        requesting = false
        timer?.cancel()
        guard recorder != nil || player != nil || live != nil else { return }
        sessionID = UUID()
        live?.stop()
        live = nil
        liveMeter.sample = (0, 0)
        recorder?.stop()
        recorder = nil
        player?.stop()
        player = nil
        recording = false
        playing = nil
        paused = false
        seconds = 0
        level = 0
        deactivate()
    }

    private func deactivate() {
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// Attach only to the view that owns the microphone or player.
private struct AudioLifecycle: ViewModifier {
    @ObservedObject var audio: PracticeAudio
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .onDisappear { audio.stop() }
            .onChange(of: phase) { newPhase in
                // Permission dialogs briefly make a scene inactive.
                if newPhase == .background || (newPhase == .inactive && !audio.requesting) {
                    audio.stop()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in
                audio.stop()
            }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { event in
                if let reason = event.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                   reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                    audio.stop()
                }
            }
            .alert("Voice practice", isPresented: Binding(
                get: { audio.issue != nil }, set: { if !$0 { audio.issue = nil } }
            )) {
                if audio.permissionDenied {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }
                Button("OK", role: .cancel) {}
            } message: { Text(audio.issue ?? "") }
    }
}

extension View {
    func audioLifecycle(_ audio: PracticeAudio) -> some View {
        modifier(AudioLifecycle(audio: audio))
    }
}
