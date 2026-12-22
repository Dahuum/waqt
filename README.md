# Muraja’a and Salat

The app opens on a private, offline Moroccan Warsh review pilot. **Today** suggests
one thumn per sitting. **My Quran** lets you pick any of the 30 juz and 60 hizb.
**Salat** keeps the existing prayer schedule, settings and widgets. No sign-in,
microphone, location or notification permission is needed for review. Prayer
calculations are local. The Salat tab uses Apple geocoding for city names.

## Personal pilot

- Days 1–3: optionally try 20 short checks each day. One random thumn per hizb
  is saved on first launch. Spot checks inform priorities without certifying recall.
- Days 4–14: try one full thumn a day with your own mushaf. Mark Firm, Rusty or
  Not yet. Paused passages resume at a chosen ayah. Missed days never add work.
- **After prayer** logs a previously firm thumn and any difficult ayah. Prayer
  assignments are deferred pending teacher review. No audio or Quran text is bundled.
- **Weekly listener** lets a person who heard all 16 firm thumns confirm a juz
  locally. This is an honor system. Later difficulties affect review priority
  while preserving that historical milestone.
- The plan lives in Application Support/Murajaa, excluded from iOS backup and
  separate from the widget App Group. Deleting the app deletes the plan.

The Warsh index adapts surah names, verse offsets and thumn boundaries from
[Noureddine El-Ahmadi’s Moroccan Muhammadi dataset v1.0.0](https://github.com/smartmaker-devs/nuralhifz-data/tree/4bea861db55490769e4b9952771d9e92b47732b5),
© 2026 Noureddine El-Ahmadi, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
Twelve boundaries fall inside an ayah. Follow the printed thumn marker there.
Check against a Moroccan copy and review with a teacher before distribution.

Run the planner checks on a machine with Swift:

```sh
swiftc App/MushafIndex.swift App/MurajaaPlan.swift Tests/MurajaaChecks.swift -o /tmp/murajaa-checks
/tmp/murajaa-checks
```

The app targets iOS 16+ and uses [Adhan-swift](https://github.com/batoulapps/adhan-swift) (MIT).

## Open & run

1. Open `SalatWidget.xcodeproj` in Xcode. Swift Package Manager resolves
   Adhan-swift automatically on first open (needs network once).
2. Select a **Development Team** for both targets so Xcode can sign them:
   - Select the project → **SalatWidget** target → *Signing & Capabilities* → pick your Team.
   - Repeat for the **SalatWidgetExtension** target.
   - Both targets already declare the App Group `group.com.dahuum.salatwidget`.
     If your account can't use that exact group, change it in **both**
     `.entitlements` files and in `AppGroup.identifier` (`Shared/SharedStore.swift`).
3. Run the **SalatWidget** scheme on a simulator or device. Open Salat and grant location when
   prompted. Then long-press the Home/Lock Screen → **Add Widget** → *Salat*.

> Simulator note: to build without signing (e.g. from the command line) use
> `xcodebuild -scheme SalatWidget -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO`.

## Project layout

```
App/        Main SwiftUI app (entry point, screens, location, notifications)
Widgets/    WidgetKit extension (timeline provider + widget views)
Shared/     Code compiled into BOTH targets (prayer math, models, shared store)
Resources/  Asset catalog + placeholder adhan sound
```

| File | Role |
|------|------|
| `Shared/PrayerTimeService.swift` | Wraps Adhan-swift: (date, coords, settings) → prayer times |
| `Shared/SharedStore.swift` | App Group `UserDefaults` bridge (settings + cached location) |
| `Shared/PrayerSettings.swift` | Codable settings: method, angles, offsets, theme, notifications |
| `Shared/PrayerModels.swift` | `PrayerName`, `PrayerTime`, `DailyPrayerTimes` |
| `App/LocationManager.swift` | CoreLocation (when-in-use), caches coords, reloads widgets |
| `App/NotificationManager.swift` | Per-prayer local notifications with a custom adhan sound |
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

The app supports five families:
`systemSmall`, `systemMedium`, `systemLarge`, and the Lock Screen
`accessoryRectangular` / `accessoryCircular`. Home Screen widgets use Minimal Card. The Lock Screen has six rectangular and two circular designs.

Add more styles as sibling views next to `MinimalCardWidgetView` and switch on
`entry.theme` inside `SalatWidgetEntryView` (`Widgets/SalatWidget.swift`).
The theme is stored in shared settings and picked in the app's Settings screen.

## The adhan sound

`Resources/adhan.caf` is a **placeholder text file**. Replace it with a real
short clip (CAF/AIFF/WAV, < 30 s) keeping the same filename, or update the
reference in `NotificationManager.swift`. Until then iOS uses the default sound.

## Bundle identifiers

- App: `com.dahuum.salatwidget`
- Widget: `com.dahuum.salatwidget.widget`
- App Group: `group.com.dahuum.salatwidget`
