# Optional Awdah progress backup

The optional account screen is limited to configured Debug builds. Release builds and unconfigured Debug builds keep the offline experience. No credentials or project identifiers are committed. A new account is created only when the user requests an email code. Saving progress requires a separate confirmation.

## Scope

One Supabase Auth user can keep one current backup. The private review plan remains the working copy and the widgets continue to use the App Group. The database stores a versioned JSON snapshot of progress, a server-generated revision and the save time. This is a recovery point, not automatic multi-device merging.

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

The first command copies the development configuration and migrations to build/awdah-local. This keeps the CLI separate from any hosted .env file. Only the simulator’s public local key is copied to the ignored App/Awdah.local.xcconfig. Xcode includes it only in the app Debug configuration. Use a simulator on the same computer as Docker. Open **Today → Progress backup** and find your email code at http://127.0.0.1:54324. The local developer configuration cannot be used on a physical iPhone. Local settings expire when the local service stops. Remove the generated override to return to unconfigured mode.

The second command drives the Swift account client with synthetic accounts. It requires Swift on the Mac or Docker on Linux. It uses a local inbox, never external mail delivery. Stop the test services with `(cd build/awdah-local && supabase stop)`. Do not commit CLI status output or logs.

Use supabase/schemas for local schema changes. Keep the resulting migration alongside the existing migration. Do not push local configuration to a remote project without a separate review of its current settings.

## Connect a hosted development build

1. Create a dedicated development project. Apply the migration and enable the Data API for this table. Confirm the existing row security policy and column grants in the target environment.
2. Enable [email OTP](https://supabase.com/docs/guides/auth/auth-email-passwordless). The email template must send the numeric {{ .Token }} code for new and returning users. Verify email delivery, abuse controls and limits before external testing.
3. Deploy the delete-account Edge Function. It checks the bearer with Auth, takes the account ID only from the verified user and calls Auth administration on the server. Verify gateway JWT settings against the project signing configuration. Keep the service role exclusively on the server. Run `deno test supabase/tests/delete-account_test.ts` for the local handler tests.
4. In the app target’s Debug build settings set AWDAH_PROJECT_REF to the 20-character project reference and AWDAH_PUBLISHABLE_KEY to the [publishable key](https://supabase.com/docs/guides/api/api-keys). Keep local overrides out of git. No account password, admin token or database connection string belongs in the app.
5. Open Today → Progress backup. A session lives only in the screen’s memory. Request a fresh email code after leaving. Confirm that the first save inserts a row and a second device sees the expected summary. Test concurrent changes, cancellation, restore, recovery and deletion with disposable accounts. Sign-out revokes the current session. Leaving the screen discards the local token without contacting the server.

A restore keeps one previous progress snapshot on the device and retains local recordings, journal and practice pairs. Never replace a remote revision blindly. If no row matches a change, refresh and compare before confirming another save. Local database tests use simulated users and do not certify a hosted project.

Before enabling any release, test live Auth, delivery and deletion on a dedicated project. Review backup retention, project access and costs. Update privacy disclosures, support, store metadata and App Store Connect answers to match actual collection. Keep offline use available.
