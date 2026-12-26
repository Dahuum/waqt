# Awdah · عودة

Awdah offers private, offline Moroccan Warsh review. **Today** suggests
one thumn per sitting. **My Quran** lets you pick any of the 30 juz and 60 hizb.
**Read** opens the offline Warsh reader. **Salat** keeps the existing prayer schedule, settings and widgets. Review works without signing in or granting permissions. Only optional voice practice asks for microphone access. Prayer
calculations are local. The Salat tab uses Apple geocoding for city names.

[App Store release guide](AppStore/README.md) · [Privacy](PRIVACY.md) · [Support](SUPPORT.md)

## How review works

- Days 1–3: optionally try 20 short checks each day. One random thumn per hizb
  is saved on first launch. Spot checks inform priorities without certifying recall.
- Days 4–14: try one full thumn a day with your own mushaf. Mark Firm, Rusty or
  Not yet. Paused passages resume at a chosen ayah. Missed days never add work.
  After “I got stuck” in prayer, that thumn joins rusty passages the next day.
  A “Not yet” practice grade joins that group after two intervening rest days.
  A spot check alone never triggers that promotion. After two repeat practice
  sessions, the planner favors an unreviewed thumn in the selected scope.
  Resuming a saved place still takes priority.
- **After prayer** logs a previously firm thumn and any difficult ayah. Prayer
  assignments are deferred pending teacher review. No audio is bundled.
- **Weekly listener** lets a person who heard all 16 firm thumns confirm a juz
  locally. This is an honor system. Later difficulties affect review priority
  while preserving that historical milestone.
- The plan lives in Application Support/Murajaa, excluded from iOS backup and
  separate from the widget App Group. Deleting the app deletes the plan.

## Offline reader

Search by Arabic name, transliteration or surah number. Switch between Read,
First word and Hidden. Tap to reveal individual ayat. The bookmark in a surah
saves a reading place separately from the bookmark in a thumn practice session.
Use the text size menu to change type size or jump to an ayah.

The reader reflows text and does not reproduce printed lines or pages.
`Resources/Warsh.txt` contains the unmodified `text` field of each entry in
`data/quran_muhammadi.json` in gid order (1–6214), one per line. Source SHA-256
`351b4239156b8361d624fa23f1f348e79aa111a16164c2f953ec69dbd649f9ff`.
The reader displays a separate basmala heading from the opening of the first
source line except at Al-Fatiha (already present) and At-Tawba.

The Warsh text, surah names, page references, verse offsets and thumn boundaries come from
[Noureddine El-Ahmadi’s Moroccan Muhammadi dataset v1.0.0](https://github.com/smartmaker-devs/nuralhifz-data/tree/4bea861db55490769e4b9952771d9e92b47732b5),
© 2026 Noureddine El-Ahmadi, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
Twelve boundaries fall inside an ayah. Follow the printed thumn marker there.
Check against a Moroccan copy and review with a teacher before distribution.

Arabic text uses [Scheherazade New](https://github.com/google/fonts/tree/main/ofl/scheherazadenew)
© 1994–2026 SIL Global, [SIL OFL 1.1](Resources/ScheherazadeNew-OFL.txt).

## Voice practice

Open a full thumn from Today or My Quran → Practice with hidden ayat → Record.
Stop to create a draft, then listen, seek, discard or keep it. Each thumn retains
a first and latest saved take, plus at most one pending draft. Keeping a third
attempt asks before replacing the latest. Today → My recordings lists all takes
and allows deletion. Removing the first makes the surviving take the new baseline.

Recordings are mono AAC, limited to ten minutes, stored in the app's private
Application Support/VoicePractice directory and excluded from backups. Leaving
practice, opening the ayah jump sheet or losing app activity stops capture.
Recording is separate from self-grading, listener confirmation and prayer logging.
Regular voice practice records only. Live recognition is a separate opt-in mode.

On an iPhone, test declining microphone access, enabling it in Settings, making
three takes, switching between first and latest, seeking, interruption, locking
the screen, reopening drafts, and deleting clips. Check that the prayer journal
and standalone reader never prompt for microphone access.

## Live recitation

Open Today → Start reciting → Live recitation. Select an ayah before opening
to start there. Tap the microphone and recite the selected thumn. The bulb
reveals one word. The repeat arrow resets the current ayah. Use the menu to
navigate if the tracker loses its place. Reduce Motion removes the moving
effects. The session never marks a passage Firm or certifies a listener.

Recognition runs locally. The model loads on a background queue when the live
screen opens. One AVAudioEngine tap feeds the recognizer and an optional AAC
draft. During speech the decoder samples the latest 3.6 seconds at most once
per 200 ms. After five results without progress, the decoder alternates pairs
of six-second and short windows until a match is found. Token timestamps help keep
overlapping audio from revealing a repeated phrase twice. Restarting the mic
or retrying an ayah resets the timing and any unconfirmed gap.
A separate meter keeps level updates out of text layout.
Queued words use shorter animation delays, and a partial transcript cannot
restart the hold between ayat. A busy decoder drops redundant windows
without stopping recording. Existing drafts block another save until kept or
discarded. The mic stops on exit, interruption, loss of app activity or after
ten minutes. No speech service, network, transcript log or cloud model is used.

The tracker matches normalized letters against the expected words in the
current thumn, but always renders the bundled Warsh text. It can match a
doubled consonant in the expected word where the text has a shadda. It may respond in
bursts, especially during elongated sounds. Gold marks indicate hints or
possible gaps after repeated results. They can be false positives. The app
stores ayah references for retry until the user grades the thumn Firm.
This is not a pronunciation, Tajweed or correctness assessment.

- [Quran ASR Tiny](https://huggingface.co/Abdou/quran-asr-tiny/tree/a291b33fd5a31cc4f212363ee1ba2d56d9710b49)
  © 2026 Abdou, [MIT](Resources/QuranASR-LICENSE.txt). The original
  `model.int8.onnx` and `tokens.txt` are renamed to `QuranASR.onnx` and
  `QuranTokens.txt`. Model SHA-256
  `58de6db034bb4f6516b3bc1c68e7a0ac4e77abffe603a550ee87b39dcd0c7ac6`.
- [sherpa-onnx 2.0.4](https://github.com/k2-fsa/sherpa-onnx/tree/v2.0.4)
  ([Apache 2.0](Resources/Sherpa-LICENSE.txt)), with ONNX Runtime 1.28.2
  ([MIT](Resources/ONNXRuntime-LICENSE.txt)). Linked only in the main app.

On device, try Al-Fatiha in airplane mode. Pause at the end of Al-Qadr 2 and
check that the opening words of ayah 3 stay hidden until recited again. Try
repeating an ayah while speaking, stopping and restarting the mic, a skipped
word, resuming mid-thumn, scrolling on long ayat, recording playback, and a
second attempt while a draft exists. Compare against your own mushaf.

Run the full offline release suite with Python 3 and Swift on macOS.

```sh
Scripts/check-release.sh
```

The app targets iOS 16+ and uses [Adhan-swift](https://github.com/batoulapps/adhan-swift) (MIT).

## Open & run

1. Open `SalatWidget.xcodeproj` in Xcode. Swift Package Manager resolves
   Adhan-swift, sherpa-onnx and ONNX Runtime on first open (needs network once).
2. Select a **Development Team** for both targets so Xcode can sign them:
   - Select the project → **SalatWidget** target → *Signing & Capabilities* → pick your Team.
   - Repeat for the **SalatWidgetExtension** target.
   - Both targets already declare the App Group `group.com.dahuum.salatwidget`.
     If your account can't use that exact group, change it in **both**
     `.entitlements` files and in `AppGroup.identifier` (`Shared/SharedStore.swift`).
3. Run the **SalatWidget** scheme on a simulator or device. Open Salat, choose Use My Location and grant access. Then long-press the Home/Lock Screen → **Add Widget** → *Awdah*.

> Simulator note: to build without signing (e.g. from the command line) use
> `xcodebuild -scheme SalatWidget -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO`.

## Project layout

```
App/        Main SwiftUI app (entry point, screens, location, notifications)
Widgets/    WidgetKit extension (timeline provider + widget views)
Shared/     Code compiled into BOTH targets (prayer math, models, shared store)
Resources/  Icon, Warsh text, font, recitation model and licenses
```

| File | Role |
|------|------|
| `Shared/PrayerTimeService.swift` | Wraps Adhan-swift: (date, coords, settings) → prayer times |
| `Shared/SharedStore.swift` | App Group `UserDefaults` bridge (settings + cached location) |
| `Shared/PrayerSettings.swift` | Codable settings: method, angles, offsets, theme, notifications |
| `Shared/PrayerModels.swift` | `PrayerName`, `PrayerTime`, `DailyPrayerTimes` |
| `App/LocationManager.swift` | CoreLocation (when-in-use), caches coords, reloads widgets |
| `App/NotificationManager.swift` | Local prayer alerts and recurring review reminders |
| `App/ContentView.swift` / `SettingsView.swift` | Main screen + settings sheet |
| `Widgets/Provider.swift` | Timeline: one entry per prayer transition, rolls into tomorrow |
| `Widgets/MinimalCardWidgetView.swift` | The default "Minimal Card" style for every family |
| `Widgets/SalatWidget.swift` | Widget config + supported families + theme routing |

## Calculation methods

Muslim World League, Umm al-Qura, ISNA (North America), Egyptian, Karachi, plus
two custom presets:

- **Morocco (Habous)** — seeds Fajr 19° / Isha 17°.
- **Custom** — set your own Fajr/Isha angles in Settings.

All methods also support per-prayer minute offsets and Hanafi/Shafi Asr.

## Widgets

Open **Today → Browse widgets** or **Salat → Settings → Browse widgets**. Previews use shared SwiftUI layouts with illustrative prayer data. Select a design in the iOS widget gallery when placing it. Each named prayer design has its own stable kind. The original Salat widget retains its existing kind. Tap a prayer preview to set a separate default for small, medium, circular and rectangular slots. Large uses Minimal Card. Named designs remain independent.

| Design | Home Screen | Lock Screen |
| --- | --- | --- |
| Salat | Small, medium, large | Circular, rectangular |
| Prayer Wave, Countdown Card, Current & Next, All Prayers List, Compact Grid, Next Prayer Detail | Medium | Rectangular |
| Ring Countdown, Current Progress | Small | Circular |
| Daily review | Small, medium | Rectangular, with no progress details |
| Finish the ayah | Small, medium | Rectangular |
| Quran shortcuts | Medium | Inline, circular, rectangular |

The gallery uses the same 480 checked cues as the extension. The signed release remains offline. See the [development account guide](supabase/README.md) for optional progress backups.

## Optional alerts

Salat schedules five days of local prayer reminders with the system sound.
Reopen Salat to refresh the schedule.

## Bundle identifiers

- App: `com.dahuum.salatwidget`
- Widget: `com.dahuum.salatwidget.widget`
- App Group: `group.com.dahuum.salatwidget`

## 1.1 development

See [the roadmap](ROADMAP.md). Read → Find a mushaf page uses the source's
`page_mushafma` references (3–640). These are whole ayat with adaptive
line wrapping. Rebuild the index with `python3 Scripts/index-pages.py PATH`
using the pinned quran_muhammadi.json above. Every source verse must match
the bundled text before generation.

Today → My daily plan can focus suggestions on one juz. The independent
Daily review widget opens Today and shows no personal details by default.
Opting in shares a dated display label, never the review file or audio.

For offline Arabic search, shared wording, widget cues and the reproducible
corpus export, see [Warsh retrieval](RETRIEVAL.md).

### Letter explorer

Read → Letter explorer shows all 35 base forms, occurrences and word and ayah counts. Open a form to filter by surah and inspect word units. Counts reflect the encoded Moroccan Warsh resource with separate marks. See the [counting rules, source and build steps](LETTER_INDEX.md), [frequency table](Reference/letters.csv), [character inventory](Reference/inventory.csv) and [portable SQLite and CSV archive](Reference/warsh-letters.zip).

### Practice and compare

Read → Compare ayat offers two examples and manual references. Save difficult pairs on Today. Use the magnifier beside an ayah to choose words directly or compare a matching passage. Review the [comparison rules](RETRIEVAL.md) or [download the offline surah map](Reference/surah-map.zip). Unzip it and open surah-map.html in a browser. It includes the text and requires no server.

### Review reminders on iPhone

Open **Today → My reminders**. Each schedule starts off. Choose the days, time, sound and optional message, then tap **Save**. A weekly listener reminder is a personal prompt. It sends nothing to your listener. By default, reminders repeat on the selected days. **Skip completed reviews** gives the Quran review schedule a rolling 21-day window and omits today after grading. Opening Awdah refreshes the window. The evening and listener schedules continue to repeat independently.

For device testing, start with location disabled. Send a ten-second test and lock the phone. Check the message, repeat with details hidden, then save a schedule a few minutes ahead. Reopen Salat and change prayer alerts. Confirm the saved reminder still arrives once. Change its time and check the old time no longer fires. Finally disable all three schedules and verify prayer alerts remain. Check the Settings shortcut with notification permission denied.

### Interacting with review alerts

Press and hold a scheduled review alert on the Lock Screen. Choose **Open Awdah** or **Remind me in 15 minutes**. Tapping the alert itself also opens the app. The ten-second preview only checks appearance and delivery. Save a schedule to test the actions.

| Saved reminder | Where it opens |
| --- | --- |
| Quran review | The passage selected by the current plan, including an unfinished review in your focus |
| Evening recall | The most recently graded passage today within your current focus, falling back to the next suggested review |
| Weekly listener | The list of juz for listener review |

Each reminder type can have one pending snooze. Saving a schedule clears snoozes and delivered review notifications. When **Skip completed reviews** is on, grading also clears a pending Quran review snooze. Neither opening an alert nor postponing it starts the microphone, assigns a grade or sends a message.

**Today → Recovery overview → Last seven days** counts distinct thumns whose latest grade falls within today and the previous six calendar days. Prayer grades count. The firm count is the subset currently marked Firm. Listener confirmations count distinct juz with a confirmation in the same window. These are current plan totals, not a session log.
