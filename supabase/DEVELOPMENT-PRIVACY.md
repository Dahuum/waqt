# Account testing in Awdah

The App Store version still runs without accounts. This notice covers the separate Debug build connected to the Awdah Supabase project. Use disposable test identities and sample progress while the service is being set up.

You can keep using Awdah offline. If you request an email sign-in, Supabase receives the email address and processes the request. A new address can create an account. When enabled, Google and Apple handle sign-in in a system browser and share authorized identity information with Supabase. Supabase can log connection details such as IP address and request time. Saving a display name is optional.

Awdah keeps a refresh token in the device Keychain while you are signed in. Signing out removes the saved session on this device. It keeps your local plan, bookmarks, journal and recordings.

Saving online stores your review plan, recall grades, dates, listener confirmations, bookmarks, current reading position and ayah check references. This information may reveal religious practice. The project administrator can access it. Automatic sync is optional and may send new progress while Awdah is active. Turning it off leaves the existing online copy in place. The app excludes your prayer journal, recordings, voice, location, practice pairs and widget settings from progress uploads.

Delete online backup removes the current online progress row. Restoring a backup keeps one previous progress snapshot locally. Deleting the app does not delete your account or online backup. Use **Account → Delete account** to delete the hosted account, profile and progress backup. The local plan stays on this device. If you cannot access the account, contact [Awdah support](mailto:support.awdah@proton.me) for deletion. Provider retention and backup expiry must be confirmed before external distribution.

The development connection check reads a fixed public sample title. It sends no sign-in token or progress.
