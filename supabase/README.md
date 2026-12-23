# Optional Awdah progress backup

This branch prepares a database migration and a local Swift snapshot codec. Awdah remains offline and account-free. No app data is sent anywhere by this change. There is no iCloud dependency.

## Scope

One Supabase Auth user can keep one current backup. The private review plan remains the working copy and the widgets continue to use the App Group. The database stores a versioned JSON snapshot of progress, a server-generated revision and the save time. This is a recovery point, not automatic multi-device merging.

Only include the following fields from the plan in a future upload.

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

## Before connecting an app build

1. Ask for informed opt-in. Keep all core review features available offline without an account. Choose a sign-in method and implement sign-out and in-app account deletion. Only use the project URL and [publishable key](https://supabase.com/docs/guides/api/api-keys) in the app. Keep privileged operations on the server.
2. Use the signed-in user's session with [row-level security](https://supabase.com/docs/guides/database/postgres/row-level-security). Insert only `progress` and retain the returned `revision`. Update or delete only where the last known revision matches. Request the result row. If no row matches or an initial insert conflicts, compare the local and remote data and ask which copy to keep. Never retry with an unconditional upsert.
3. Before restoring, validate all nested keys, numbers, thumn and ayah boundaries, dates and grades against this edition. Preview the changes, keep a local recovery copy and preserve the local prayer journal and recordings. Test a restore on a second device.
4. Test with real Supabase Auth and the Data API in development. Verify the project privacy settings, backup retention, deletion handling and costs. Update the privacy policy, in-app wording, privacy manifest, store listing, and App Store Connect disclosures before shipping any network-enabled build.
