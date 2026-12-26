# Optional Awdah progress backup

The optional account screen is limited to configured Debug builds. Release builds and unconfigured Debug builds keep the offline experience. App/Development.xcconfig contains the hosted project reference and publishable client key. No privileged key is shipped. Users can choose email or a configured identity provider. Saving progress requires a separate confirmation.

## Scope

One Supabase Auth user can keep one current backup. The private review plan remains the working copy and the widgets continue to use the App Group. The database stores a versioned JSON snapshot of progress, a server-generated revision and the save time. Automatic sync is optional. It uses one revision per account and pauses on divergent edits.

The snapshot includes only these fields.

- `spots`, `samples`, `reviews`, `heard` and `bookmarks`
- `active`, `readingPlace` and `liveChecks` when present

Keep original dates in Swift JSONEncoder's default date format. Never serialize the whole plan for upload. Exclude the prayer journal, location, notification settings, voice recordings, microphone data and transcripts. Review grades can still reflect prayer feedback. Hifz progress itself is sensitive. The database checks the top-level shape, size and ranges for the active thumn and reading place. It does not verify every nested entry or encrypt content from the project administrator.

## Development checks

Run `Scripts/check-backup-db.sh` with PostgreSQL installed. It creates a temporary socket-only database with stand-ins for the Auth schema and roles, tests two synthetic users, then tears it down. It does not exercise live Supabase Auth or the REST API. Run `Scripts/check-release.sh` for Swift snapshot tests.

Review the SQL before applying it to a dedicated development project. The migration assumes the standard Supabase Auth schema, roles and `auth.uid()`. In a disposable local Supabase stack, run the migration once and the isolation test as the database owner. The test uses synthetic users and rolls back its changes.

```sh
psql "$LOCAL_TEST_DATABASE_URL" -X -v ON_ERROR_STOP=1 -f supabase/migrations/20261222000100_review_backups.sql
psql "$LOCAL_TEST_DATABASE_URL" -X -v ON_ERROR_STOP=1 -f supabase/tests/owner_isolation.sql
```

## Test accounts locally

With Docker running and Supabase CLI 3.8 installed, run these commands from the repository root.

```sh
Scripts/start-accounts.sh
Scripts/test-accounts.sh
```

The first command copies the development configuration and migrations to build/awdah-local. This keeps the CLI separate from any hosted .env file. Only the simulator’s public local key is copied to the ignored App/Awdah.local.xcconfig. Xcode includes it only in the app Debug configuration. Use a simulator on the same computer as Docker. Open **Today → Account and sync** and find your email code at http://127.0.0.1:54324. The local developer configuration cannot be used on a physical iPhone. Local settings expire when the local service stops. Remove the generated override to return to the hosted development settings.

The second command drives the Swift account client with synthetic accounts. It requires Swift on the Mac or Docker on Linux. It uses a local inbox, never external mail delivery. Stop the test services with `(cd build/awdah-local && supabase stop)`. Do not commit CLI status output or logs.

Use supabase/schemas for local schema changes. Keep the resulting migration alongside the existing migration. Do not push local configuration to a remote project without a separate review of its current settings.

## Hosted development setup

The hosted callback and six-digit, ten-minute OTP settings are applied. The scoped settings are recorded in `supabase/hosted/config.jsonc`. Use this file as the staging workspace’s supabase/config.jsonc when previewing hosted auth changes. Keep local templates out of hosted pushes until custom SMTP is configured. Default emails use links and are limited to project team addresses. The delete-account function is active with gateway JWT verification. Anonymous POST returned 401. Signed-in deletion passed the two-user hosted integration test. Public email delivery still requires a configured mail provider and testing.

The project has private tables for display names and progress. The temporary todos migration holds one fixed, publicly readable title for the simulator test. Anonymous access is revoked on both private tables. User deletion cascades to both. The app never receives the database password or an administrative key.

1. Log in with the standalone Supabase CLI. Review the linked project before changing hosted settings. Compare remote and local configuration before deploying. The local config intentionally disables both external providers until their OAuth credentials exist.
2. Add `awdah://auth/callback` to the redirect allowlist and configure both email templates. The numeric code uses `{{ .Token }}`. A link template can use Supabase’s confirmation URL. Use the requesting device. Test SMTP delivery and rate limits before admitting external users.
3. Configure [Google](https://supabase.com/docs/guides/auth/social-login/auth-google) and [Apple](https://supabase.com/docs/guides/auth/social-login/auth-apple) for web OAuth. The provider callback is `https://mcgwisezjbrjlpealmxa.supabase.co/auth/v1/callback`. Configure provider credentials in Supabase. Keep secrets out of Xcode, source control and chat. Each login uses an ephemeral system browser session and a one-time PKCE verifier.
4. Deploy the delete-account function after confirming the target. It resolves the bearer through Auth and derives the owner ID from the verified user. Run `deno test supabase/tests/delete-account_test.ts`. Verify the gateway and Auth administration integration with disposable users on the target before enabling production.
5. Run Awdah in Debug. In Today → Account and sync, use Check connection while the test table exists. Verify signup, repeat sign-in, profile edits, explicit saving, restoration, automatic sync, conflicts and account deletion with two test accounts and two devices.

## Session and sync behavior

The refresh token and pending email verifier are Keychain items scoped to the project and accessible only on this device while unlocked. Sign-out removes the local session and sync marker and attempts server sign-out. Progress remains on the device. Guest use never requires a network request.

Manual save and restore require confirmation. Enabling sync saves this device’s copy first. The sync marker stores the owner ID, server revision and a digest of the last agreed snapshot. The app checks for changes after local edits and on foreground entry. A remote-only change restores the remote progress and retains one local recovery copy. A local-only change writes against the previous revision. A missing remote row or changes on both sides pause sync until the user chooses a copy. The app never automatically merges the journal or recordings.

Before enabling any release, verify each provider, email delivery and account deletion on the target. Update privacy disclosures, App Store Connect answers and review notes to match actual collection. Keep offline access available.
