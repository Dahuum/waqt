# Awdah 1.1 and beyond

Keep 1.0 on main while it is in review. Develop on feature/awdah-1.1. Keep the existing app identifier, App Group, saved plans, drafts and Salat widget kind. No paywall, ads, streak penalties or required account. Every essential practice feature works offline.

## 1.1 release sequence

1. **Recite.** Reduce delay between microphone input and confirmed words. Test the same short and long passages on an older and newer iPhone, both with saving enabled and disabled. Compare missed words, duplicate reveals, latency and battery use against build 2. Check interruptions, permission denial, silence, Reduce Motion and the final word. Keep hints separate from judgments.
2. **Recover.** Prioritize interrupted passages and rusty reviews. Return prayer difficulties the next day and retest hard practice after two rest days. Give the reader a direct way back to a difficult verse. Offer an optional juz focus and preserve the full 60-hizb diagnostic. Simulate missed days, changing focus, all 480 thumns, full recovery and listener confirmation. Review prayer wording with a Moroccan Warsh teacher before release.
3. **Find a page.** Index the pinned Moroccan Muhammadi source by page_mushafma. Validate each verse against the bundled text. Offer offline page selection, adjacent pages, bookmarks, hidden text and large type. Label verse grouping clearly. Before claiming printed fidelity, verify page breaks, split ayat, lines, signs and font rights against the same physical edition with a qualified reader.
4. **Return from the Home Screen.** Add a separate revision widget. Default to a private shortcut. Share only a user-enabled, dated display summary. Expire stale entries, clear on opt-out, and preserve prayer settings. Test midnight, time zone changes, widget refresh and both links on a device.
5. **Polish and distribute.** Favor system navigation and controls, with availability checks for glass styles. Test contrast, VoiceOver, Arabic, large text, iPad and the minimum iOS version. Recheck Apple SDK requirements before delivery. Validate upgrade from 1.0, refresh screenshots and review notes, and use TestFlight before a signed submission. Keep the 1.0 archive and use a higher build number for any fix.

## Separate opt-in backup milestone

Start with a versioned whitelist and local round-trip tests. Preserve the local journal and recordings across restore. Reject malformed references before changing a plan. Use the Supabase migration and owner-isolation tests on a private staging project. Add optional auth, Keychain session storage, explicit backup, conflict detection, restore preview, deletion and sign-out. Never embed a service key. No automatic upload on upgrade. Update privacy disclosures and test two independent accounts, revocation, offline failures and interrupted restores before enabling cloud features.

## Later work

Obtain licensed reciter audio and timings. Test synchronization at split thumns. Add teacher-reviewed similar-verse drills and an upkeep rotation after all 30 listener confirmations. Keep experimental recognition out of prayer. Assess progress with volunteer returners using consensual feedback instead of background tracking.

## Widget experiments after the first four widget types

- **Where do the verses diverge?** Show a common opening, then let the reader pick between two references in the app. Use teacher-reviewed pairs before making it a quiz.
- **Continue the page.** Start from the saved Muhammadi page with the text hidden. Resolve the bookmark inside the app so the widget never needs the page number.
- **Hizb compass.** Offer eight dots for the selected hizb, one per thumn. Share only an opt-in progress summary. Avoid missed-day counts.
- **Listener preparation.** Open a private list of passages ready to recite to a listener. Confirm completion in the app only.
- **After prayer.** Provide a shortcut to voluntary reflection. Keep the phone out of salah and leave prayer history inside the app.

The [Warsh concordance](RETRIEVAL.md) documents offline word indexing, counting rules and comparison and practice tools. Keep all search and similarity features deterministic and local.

## December 2026 device test pass

- Today → Recovery overview. Expand hizb 1 and 60, open a thumn, grade it and return. Confirm the number of firm thumns updates. Check one optional refresher at seven days or fourteen days for a heard juz. These intervals are product defaults for trial.
- Read → Repeated wording. Compare Al-Rahman with and without the cross-surah option. The familiar whole-ayah refrain occurs 31 times within this surah in the pinned index. The cross-surah filter excludes that group. Surah selection filters groups and preserves Quran-wide counts.
- Daily review. With sharing off, verify the medium widget has no personal progress. Enable sharing, tap the progress bar to open My Quran and tap the body to open Today. Disable sharing and check refresh.
- My reminders. Try Skip completed reviews before the scheduled time. Grade a passage, then check today’s review alert is omitted. Confirm the evening schedule is unaffected. Try a weekday change and location denial.
- Live recitation. Try a pause after an uncertain word, Reduce Motion, and a burst spanning two ayat. Verify against the mushaf with a reader. Record actual latency on hardware before making speed claims.
- Test Arabic and French with enlarged text and VoiceOver. Check long surah names, counts, dates, permission prompts, custom reminder text, plural forms, RTL controls and Arabic text order. The interface catalog does not alter the verified Quran source.
- Keep public account rollout gated on verified email delivery, Apple and Google credentials, device sync checks and review of privacy disclosures.
