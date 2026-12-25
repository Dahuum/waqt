# Awdah 1.1 release guide

Awdah is free, with no ads, subscription, purchase, sign-in or paid widget. Keep the existing bundle IDs to preserve the app’s data container and widget connection.

## 1. Create the app record

In [App Store Connect](https://appstoreconnect.apple.com/apps), choose **Apps → + → New App**. If a record already exists for this bundle ID, use it.

| Field | Suggested entry |
| --- | --- |
| Platform | iOS (iPhone and iPad) |
| App name | Awdah – Warsh Quran |
| Primary language | English (U.S.) |
| Bundle ID | `com.dahuum.salatwidget` |
| SKU for a new record | `AWDAH-IOS-001` |
| Version | 1.1 |
| Price | Free |
| Primary / secondary category | Education / Reference |
| Privacy policy URL | https://github.com/Dahuum/waqt/blob/main/PRIVACY.md |
| Support URL | https://github.com/Dahuum/waqt/blob/main/SUPPORT.md |
| Release option | Manual release after approval |

Apple checks name and SKU availability when you create the record. The on-device name is Awdah. Use your own legal rights-holder name for copyright. Choose availability and complete applicable agreements and business status in your account.

Use a monitored public mailbox for support and privacy requests. Set it with `python3 Scripts/support-email.py --set ADDRESS` and publish the changed app and both Markdown pages together. The contact screen stays hidden if the address is empty. Keep old addresses working for people on older versions. Follow [Apple’s support URL guidance](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/) and provide any additional contact details required for your markets. Enter private App Review contact details separately in App Store Connect.

Before submission, check both public pages while signed out. Open **Contact support** from Today → How it works and Salat → Settings. Check the recipient and topic, cancel without sending, then verify the copy button works with webmail. Confirm delivery and replies with a test message from another account. Check that replies use the public address and display name.

## 2. Archive from the Mac

Sign in to Xcode with the enrolled team. Confirm that both targets use team `4AYT2S37NZ`, that `com.dahuum.salatwidget.widget` is the extension ID, and that both targets have `group.com.dahuum.salatwidget`. Use a current supported Xcode with the [required iOS SDK](https://developer.apple.com/support/upcoming-requirements/). The minimum device OS is iOS 16.

From the project folder run

```sh
git fetch origin
git switch feature/awdah-1.1
git pull --ff-only origin feature/awdah-1.1
./Scripts/archive.sh
```

The script runs the checks, prepares the store materials, allows Xcode to update automatic provisioning, verifies the signed app and extension, and opens the archive locally. It does not upload. The default build is 3. If that build has already been uploaded for this version, run the script with a higher unused build number, for example `BUILD_NUMBER=4 ./Scripts/archive.sh`. You can also select **SalatWidget → Any iOS Device → Product → Archive** in Xcode.

In Organizer, validate the archive and check the generated privacy report. Choose **Distribute App → App Store Connect → Upload**. [Apple’s upload instructions](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/) cover processing and build selection.

## 3. Check the build and listing

Before submitting 1.1, publish the reviewed support and privacy changes on main. The App Store URLs and in-app links reference main. Keep the pending 1.0 submission separate. Check the [update notes](en-US/whats_new.txt) against the exact signed build.

- Install over a test copy of 1.0 with an existing plan, both widgets configured for Salat, a bookmark and a saved take. Verify each item before grading any new attempts. Deleting the app removes the private files.
- In Today, focus on Juz 30, resume from a difficult ayah, then switch back to All 30 juz. Compare the recommendation with the saved place. Verify the Daily review widget starts with no passage, respects the display toggle, and returns to the shortcut at midnight.
- Open Read → Find a mushaf page. Try 3, ٤, 640 and an out-of-range number. Test previous and next, a bookmarked ayah, hidden ayat and the largest type size. Compare page references against the Moroccan Muhammadi edition.
- Compare live recitation to build 2 with the same passage, room and iPhone. Test silence, fast transitions, repeated phrases, Reduce Motion and recording interrupted by an incoming call. Do not send personal recordings to support.


Open `build/AppStore/index.html` on your Mac for copy buttons and the screenshot gallery. To prepare just these materials without signing, run the following from the project folder.

```sh
python3 Scripts/store-packet.py
open build/AppStore/index.html
```

The output also includes `build/Awdah-AppStore.zip` for moving the listing and images between computers. The ZIP contains no app binary, signing credentials or personal contact details.

- In TestFlight, verify a clean install and an update over your previous build. Check saved progress, draft playback and deletion, airplane-mode reading, repeated ayat, microphone denial, and background interruption. Compare Warsh text and split thumn markers with a trusted Moroccan mushaf before public release.
- Test location denial, subsequent grant and revocation, local reminders and both widget families on a real device. Tap a widget to open Salat. Confirm the displayed schedule against the selected method and local timetable.
- Copy [name](en-US/name.txt), [subtitle](en-US/subtitle.txt), [description](en-US/description.txt), [keywords](en-US/keywords.txt), [promotional text](en-US/promotional_text.txt) and [review notes](review-notes.txt) into the corresponding fields. Sign-in is not required.
- Drag the [screenshots](screenshots/) into the matching iPhone and iPad sections. Lead with the reader, followed by Compare ayat, Today, Live recitation, the library, My Quran, the letter explorer and both widget galleries. Inspect each image against [Apple’s screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/).
- Complete the age rating questionnaire for the actual app. Confirm content rights for the licensed Warsh data, font, voice model and libraries listed in the [project notes](../README.md). No third-party recitation audio is distributed.
- The proposed [App Privacy](https://developer.apple.com/app-store/app-privacy-details/) answer is **Data Not Collected**. Recordings, matching and review history are local. Apple handles city geocoding. There is no developer analytics or tracking service. Confirm this assessment using the archive, all linked SDKs and your support practices before publishing.
- Answer export compliance in App Store Connect for the actual signed build. No legal declaration was hard-coded in the app. Confirm any regional requirements, including any trader details requested by Apple, directly in the account.

## 4. Submit when ready

Select the processed build, check that pricing is Free and that the release option is manual, then [add the version for review and submit](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-app/). After approval, release the version when ready.

## Check Warsh study on a device before shipping

- In airplane mode, open Compare ayat and choose Same opening, different ending. Check that the original Arabic remains readable with both Base letters and Include marks. Repeat at a larger text size.
- Choose Practice from memory. Reveal the answer, save a mix-up, switch sides and repeat. Relaunch and check that Today shows one saved pair and the thumn grade is unchanged.
- Choose Same ayah, different continuation. Reveal both answers and verify each continuation against its own surah in the reader.
- From an ayah’s magnifier, choose Search words from this ayah. Select a phrase and compare results with a typed search. Check that filtering by page or thumn uses the first word of each match.
- After updating over an existing installation, verify earlier review grades, recordings and the Home Screen widget.

## Widget placement checks on a physical device

- Open Today → Browse widgets. Compare the Home Screen and Lock Screen previews with the installed widgets. Check both light and dark appearances.
- Add Prayer Wave and Countdown Card together. Add Ring Countdown and Current Progress together in circular slots. Tap a different preview in the app. The original Salat widget of the same size should change. The four named designs should stay unchanged.
- Test Daily review and Finish the ayah in both galleries. Verify the Lock Screen never exposes the private review passage. Confirm the two-word opening against its reader destination.
- Test Quran shortcuts above and below the clock and on the Home Screen. Confirm bookmark, Today and My Quran destinations. Set or revoke location access and check every prayer widget refreshes.

## Refresh screenshots after UI changes

Trigger the [release check](https://github.com/Dahuum/waqt/actions/workflows/store-check.yml). Download both simulator artifacts, place the PNGs together in `build/captures`, and run `Scripts/prepare-screenshots.sh build/captures` with ImageMagick installed. The simulator files have an alpha channel. The script checks every pixel is opaque, converts to RGB and compares all color values. Review the results in `build/store-ready` before replacing the corresponding files in `AppStore/screenshots`. Run `python3 Scripts/store-packet.py` again to refresh the upload materials.
