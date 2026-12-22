import SwiftUI
import AVFoundation

private func elapsed(_ seconds: TimeInterval) -> String {
    String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
}

/// Shown only in an individual thumn's practice reader, never in the prayer journal.
struct VoicePracticeBar: View {
    let passage: Passage
    let readerCovered: Bool
    @StateObject private var audio = PracticeAudio()
    @State private var takes: [VoiceTake] = []
    @State private var showingAttempts = false

    var body: some View {
        VStack(spacing: 6) {
            if audio.recording {
                HStack(spacing: 12) {
                    Text(elapsed(audio.seconds)).monospacedDigit()
                    ProgressView(value: audio.level).accessibilityLabel("Microphone level")
                    Button { audio.stop() } label: {
                        Label("Stop", systemImage: "stop.fill")
                    }.buttonStyle(.borderedProminent)
                }
            } else if takes.contains(.draft) {
                Button { showingAttempts = true } label: {
                    Label("Review new attempt", systemImage: "waveform")
                        .frame(maxWidth: .infinity)
                }.buttonStyle(.borderedProminent)
            } else {
                HStack {
                    Button { audio.requestRecording(in: passage) } label: {
                        Label(audio.requesting ? "Requesting…" : "Record", systemImage: "mic.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(audio.requesting)
                    if !takes.isEmpty {
                        Button { showingAttempts = true } label: {
                            Label("Listen", systemImage: "headphones").frame(maxWidth: .infinity)
                        }.disabled(audio.requesting)
                    }
                }.buttonStyle(.bordered)
            }
            Text(audio.recording ? "Recording · Stop to save a private draft" :
                    takes.contains(.draft) ? "Listen, keep or delete this draft." : "Only on this device · Up to 10 minutes")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal).padding(.vertical, 8)
        .background(.regularMaterial)
        .onAppear { refresh() }
        .onChange(of: readerCovered) { covered in if covered { audio.stop() } }
        .onChange(of: audio.recording) { active in if !active { refresh() } }
        .audioLifecycle(audio)
        .sheet(isPresented: $showingAttempts, onDismiss: refresh) {
            NavigationStack {
                AttemptList(passage: passage)
                    .toolbar { Button("Done") { showingAttempts = false } }
            }
        }
    }

    private func refresh() {
        takes = VoiceFiles.local.takes(in: passage)
    }
}

struct VoiceLibrary: View {
    @State private var passages: [Passage] = []
    @State private var failed = false

    var body: some View {
        List {
            Section {
                if failed {
                    Text("Couldn’t load your recordings. Try again after unlocking your device.")
                } else if passages.isEmpty {
                    Text("Open a thumn, choose Practice with hidden ayat, then tap Record. Your attempts will appear here.")
                } else {
                    ForEach(passages) { p in
                        NavigationLink { AttemptList(passage: p) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(p.range).font(.headline)
                                Text(p.location).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } footer: {
                Text("Your recordings stay on this device and are excluded from backups. Deleting Awdah removes them. Recording never changes your grade or listener status.")
            }
        }
        .navigationTitle("My recordings")
        .onAppear {
            do {
                passages = try VoiceFiles.local.passages()
                failed = false
            } catch { failed = true }
        }
    }
}

private struct AttemptList: View {
    let passage: Passage
    @StateObject private var audio = PracticeAudio()
    @State private var clips: [Clip] = []
    @State private var deletion: VoiceTake?
    @State private var replacing = false
    private let files = VoiceFiles.local

    private struct Clip: Identifiable {
        let id: VoiceTake
        let date: Date?
        let duration: TimeInterval?
    }

    var body: some View {
        List {
            Section {
                Text(passage.range).font(.title2.bold())
                Text(passage.location).foregroundStyle(.secondary)
            }
            if clips.isEmpty { Text("No recordings for this thumn.") }
            ForEach(clips) { clip in
                Section(clip.id.title) {
                    if let date = clip.date {
                        Text(date.formatted(date: .abbreviated, time: .shortened))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let duration = clip.duration {
                        playback(clip.id, duration: duration)
                        if clip.id == .draft {
                            Button("Keep this attempt") {
                                audio.stop()
                                if clips.contains(where: { $0.id == .latest }) {
                                    replacing = true
                                } else { keep() }
                            }
                        }
                    } else {
                        Text("This recording is incomplete or unavailable.")
                    }
                    Button(role: .destructive) {
                        audio.stop()
                        deletion = clip.id
                    } label: {
                        Label(clip.id == .draft ? "Discard draft" : "Delete recording", systemImage: "trash")
                    }
                }
            }
            Section {
                Text("Awdah keeps your first and most recent saved attempts for each thumn. A draft stays here until you keep or discard it.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Listen back")
        .navigationBarTitleDisplayMode(.inline)
        .audioLifecycle(audio)
        .onAppear { refresh() }
        .confirmationDialog("Replace the latest saved attempt? Your first will stay.",
                            isPresented: $replacing, titleVisibility: .visible) {
            Button("Replace latest", role: .destructive) { keep() }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Permanently delete this attempt?",
                            isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }),
                            titleVisibility: .visible, presenting: deletion) { take in
            Button("Delete", role: .destructive) {
                do { try files.delete(take, in: passage) }
                catch { audio.issue = "Couldn’t delete that recording." }
                refresh()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    @ViewBuilder
    private func playback(_ take: VoiceTake, duration: TimeInterval) -> some View {
        let active = audio.playing == take
        let running = active && !audio.paused
        Button { audio.play(take, in: passage) } label: {
            HStack {
                Label(running ? "Pause" : (active ? "Resume" : "Play"),
                      systemImage: running ? "pause.fill" : "play.fill")
                Spacer()
                if active { Text(elapsed(audio.seconds) + " /").monospacedDigit() }
                Text(elapsed(duration)).monospacedDigit()
            }
        }
        if active {
            Slider(value: Binding(
                get: { min(duration, audio.seconds) },
                set: { audio.seek(to: $0) }
            ), in: 0...duration)
            .accessibilityLabel("Playback position")
            .accessibilityValue(elapsed(audio.seconds))
        }
    }

    private func keep() {
        do { try files.saveDraft(in: passage) }
        catch { audio.issue = "Couldn’t keep this attempt. Your saved recordings haven’t changed." }
        refresh()
    }

    private func refresh() {
        clips = files.takes(in: passage).map { take in
            let url = files.url(for: take, in: passage)
            let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            let duration = (try? AVAudioPlayer(contentsOf: url).duration) ?? 0
            return Clip(id: take, date: date, duration: duration.isFinite && duration > 0 ? duration : nil)
        }
    }
}
