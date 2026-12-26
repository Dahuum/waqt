import SwiftUI
import UIKit

struct LiveRecitation: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @EnvironmentObject private var store: ReviewStore
    @StateObject private var audio = PracticeAudio()
    @AppStorage("reader.fontSize") private var fontSize = 32
    @State private var tracker: RecitationTracker
    @State private var verse: Int
    @State private var shown: Int
    @State private var save = true
    @State private var hasDraft = false
    @State private var attempts = false
    @State private var started = false
    @State private var navigationID = UUID()
    @State private var finished = false
    @State private var oldIdleSetting = false
    let passage: Passage

    init(passage: Passage, start: Int, corpus: WarshText) {
        self.passage = passage
        let track = RecitationTracker(corpus: corpus, passage: passage, start: start)
        _tracker = State(initialValue: track)
        _shown = State(initialValue: track.cursor)
        _verse = State(initialValue: start)
    }

    private var range: Range<Int> { tracker.ranges[verse] ?? 0..<0 }
    private var surah: Int { Passage.surah(verse) }
    private var ayah: Int { verse - MushafIndex.surahs[surah] + 1 }
    private var checks: [Int] {
        Array(Set(tracker.checks.map { tracker.words[$0].verse })).sorted()
    }

    var body: some View {
        VStack(spacing: 12) {
            header
            if finished {
                summary
            } else {
                stage
                    .id(verse)
                    .transition(reduce ? .identity : .asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 7)),
                        removal: .opacity.combined(with: .offset(y: -7))))
                controls
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .foregroundStyle(NightPalette.pearl)
        .background { RecitationSky() }
        .preferredColorScheme(.dark)
        .tint(NightPalette.mint)
        .audioLifecycle(audio)
        .onAppear {
            LiveInput.prepareModel()
            oldIdleSetting = UIApplication.shared.isIdleTimerDisabled
            refresh()
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = oldIdleSetting }
        .onChange(of: audio.recording) { recording in
            UIApplication.shared.isIdleTimerDisabled = recording || oldIdleSetting
            if recording { started = true }
            else {
                refresh()
                if started { remember() }
            }
        }
        .sheet(isPresented: $attempts, onDismiss: refresh) {
            NavigationStack {
                AttemptList(passage: passage)
                    .toolbar { Button("Done") { attempts = false } }
            }
        }
        // A single reveal loop consumes newer results while it runs. Keying
        // this to every partial transcript used to restart the ayah hold.
        .task(id: revealID) {
            if revealID != nil { await revealMatches() }
        }
    }

    private var revealID: UUID? {
        guard !finished, shown < tracker.cursor || shown == range.upperBound else { return nil }
        return navigationID
    }

    private var header: some View {
        VStack(spacing: 14) {
            HStack {
                Button {
                    audio.stop()
                    if started { remember() }
                    dismiss()
                } label: {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                        .background(.thinMaterial, in: Circle())
                }.accessibilityLabel("Close live recitation")
                Spacer()
                VStack(spacing: 3) {
                    Text(MushafIndex.arabic[surah]).font(.title2.bold())
                    Text(passage.location).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Menu {
                    Button("Repeat this ayah") { move(to: verse) }
                    Button("Start thumn again") { move(to: passage.first) }
                    Button("Go to previous ayah") { move(to: verse - 1) }
                        .disabled(verse == passage.first)
                    Button("Go to next ayah") { move(to: verse + 1) }
                        .disabled(verse == passage.last)
                    if !checks.isEmpty {
                        Section("Hints and possible gaps") {
                            ForEach(checks, id: \.self) { id in
                                Button(Passage.reference(id)) { move(to: id) }
                            }
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44)
                        .background(.thinMaterial, in: Circle())
                }.accessibilityLabel("Recitation options")
            }
            ProgressView(value: Double(shown), total: Double(max(1, tracker.words.count)))
                .accessibilityLabel("Thumn position")
                .animation(reduce ? nil : .easeOut(duration: 0.34), value: shown)
        }
    }

    private var stage: some View {
        VStack(spacing: 8) {
            AyahSeal(number: ayah)
            GeometryReader { area in
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        AyahLines {
                            ForEach(range, id: \.self) { index in
                                RevealingWord(text: tracker.words[index].text,
                                              visible: index < shown,
                                              uncertain: tracker.checks.contains(index),
                                              leadingWord: index == shown - 1 && shown < range.upperBound,
                                              fontSize: CGFloat(fontSize) + 5, reduce: reduce)
                                    .equatable()
                                    .id(index)
                            }
                        }
                        .environment(\.layoutDirection, .leftToRight)
                        .frame(maxWidth: 650, minHeight: area.size.height)
                        .frame(maxWidth: .infinity)
                    }
                    .onChange(of: shown) { newCount in
                        guard range.contains(newCount - 1),
                              newCount == tracker.cursor || newCount == range.upperBound else { return }
                        withAnimation(reduce ? nil : .easeOut(duration: 0.16)) {
                            proxy.scrollTo(newCount - 1)
                        }
                    }
                }
                if shown == range.lowerBound && tracker.cursor == shown {
                    VStack(spacing: 12) {
                        Text(Passage.reference(verse)).font(.title2.weight(.medium))
                        Text(audio.recording ? "Listening for the first word…" : "Recite from memory")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(false)
                }
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 13) {
            Group {
                if audio.recording {
                    ListeningMeter(meter: audio.liveMeter, saving: save)
                } else if hasDraft {
                    Button("Review saved draft") { attempts = true }
                } else {
                    Toggle("Save a private recording", isOn: $save)
                        .font(.subheadline).frame(maxWidth: 350).disabled(audio.requesting)
                }
            }
            .frame(minHeight: 44)
            HStack {
                Button { move(to: verse) } label: {
                    Image(systemName: "arrow.counterclockwise").frame(width: 48, height: 48)
                        .background(.thinMaterial, in: Circle())
                }.accessibilityLabel("Repeat ayah")
                Spacer()
                Button {
                    if audio.recording { audio.stop() }
                    else {
                        tracker.resetAudio()
                        audio.requestRecording(in: passage, save: save) { result in
                            let before = tracker.cursor
                            tracker.hear(result)
                            return tracker.cursor > before
                        }
                    }
                } label: {
                    Group {
                        if audio.requesting { ProgressView().tint(NightPalette.ink) }
                        else { Image(systemName: audio.recording ? "stop.fill" : "mic.fill") }
                    }
                        .font(.title).frame(width: 72, height: 72)
                        .foregroundStyle(NightPalette.ink)
                        .background(NightPalette.mint, in: Circle())
                        .overlay(Circle().stroke(NightPalette.mint.opacity(0.38), lineWidth: 1)
                            .scaleEffect(reduce ? 1.1 : (audio.recording ? 1.16 : 1.08)))
                        .shadow(color: NightPalette.mint.opacity(0.25), radius: 18)
                        .animation(reduce ? nil : .easeOut(duration: 0.18), value: audio.recording)
                }
                .disabled(audio.requesting)
                .accessibilityLabel(LocalizedStringKey(audio.recording ? "Stop listening" : "Start listening"))
                Spacer()
                Button { tracker.hint() } label: {
                    Image(systemName: "lightbulb").frame(width: 48, height: 48)
                        .background(.thinMaterial, in: Circle())
                }
                .disabled(shown != tracker.cursor || shown >= range.upperBound)
                .accessibilityLabel("Reveal next word")
            }
            .frame(maxWidth: 350)
            Text(LocalizedStringKey(footer))
                .font(.footnote).multilineTextAlignment(.center).foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
        }
    }

    private var footer: String {
        if audio.requesting { return "Waiting for microphone access…" }
        if !audio.recording && hasDraft { return "Your draft is safe. Tap the mic to practice without saving." }
        if !audio.recording { return "Tap the mic to begin · On device · 10 min limit" }
        if !tracker.checks.isEmpty { return "Gold words are hints or possible gaps. Check them yourself." }
        return "Tap the bulb for a word · Check uncertain matches"
    }

    private var summary: some View {
        ScrollView {
            VStack(spacing: 20) {
                AyahSeal(number: ayah)
                Text("End of this thumn").font(.title.bold())
                if hasDraft { Button("Listen to your attempt") { attempts = true }.buttonStyle(.bordered) }
                if !checks.isEmpty {
                    Text("Hints and possible gaps").font(.headline)
                    Text("Tap an ayah to try it again. The recognizer can mishear you.")
                        .multilineTextAlignment(.center).foregroundStyle(.secondary)
                    ForEach(checks, id: \.self) { id in
                        Button(Passage.reference(id)) { move(to: id) }
                    }
                }
                Button("Return to self-grading") { dismiss() }.buttonStyle(.borderedProminent)
            }.padding(.vertical, 24)
        }
    }

    // This only animates words already matched by the model or requested as
    // hints. It never estimates a reader's speed or advances through silence.
    @MainActor private func revealMatches() async {
        // Keep a burst on one cadence instead of slowing down at its tail.
        var cadence = UInt64.max
        while !Task.isCancelled && !finished {
            if shown < tracker.cursor && shown < range.upperBound {
                let backlog = tracker.cursor - shown
                cadence = min(cadence, RevealTiming.wordDelay(backlog: backlog, reduceMotion: reduce))
                if reduce { shown = min(tracker.cursor, range.upperBound) }
                else { shown += 1 }
                if cadence > 0 && shown < range.upperBound {
                    do { try await Task.sleep(nanoseconds: cadence) } catch { return }
                }
            } else if shown == range.upperBound {
                // Wait briefly for the last word to settle. When the reciter
                // is already in the next ayah, use a shorter crossfade.
                cadence = UInt64.max
                let minimum = RevealTiming.boundaryDelay(ahead: true, reduceMotion: reduce)
                let hold = RevealTiming.boundaryDelay(ahead: false, reduceMotion: reduce)
                do {
                    try await Task.sleep(nanoseconds: minimum)
                    // New speech may have arrived while the last word faded in.
                    // End the extra hold as soon as a new match arrives.
                    var remaining = hold - minimum
                    while tracker.cursor == shown && remaining > 0 {
                        let slice = min(remaining, 20_000_000)
                        try await Task.sleep(nanoseconds: slice)
                        remaining -= slice
                    }
                } catch { return }
                guard !Task.isCancelled else { return }
                if verse == passage.last {
                    audio.stop()
                    finished = true
                    remember()
                } else {
                    withAnimation(reduce ? nil : .easeInOut(duration: 0.2)) { verse += 1 }
                }
            } else { return }
        }
    }

    private func move(to id: Int) {
        guard tracker.ranges[id] != nil else { return }
        navigationID = UUID()
        audio.resetWindow()
        tracker.jump(to: id)
        verse = id
        shown = tracker.cursor
        finished = false
    }

    private func refresh() {
        hasDraft = VoiceFiles.local.takes(in: passage).contains(.draft)
        if hasDraft { save = false }
    }

    private func remember() {
        store.update { plan in
            if !finished { plan.resume(passage, at: verse) }
            plan.noteChecks(checks, for: passage)
        }
    }
}
