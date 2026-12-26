# Awdah account verification

[The hosted connection run](https://github.com/Dahuum/waqt/actions/runs/51859901117) built the Debug app and launched a disposable iPhone simulator. The app requested the single public test title through its own Swift client using the publishable key. It wrote a success marker only after decoding the exact title. The captured [account screen](ios-connection.png) shows this result. This test requires no personal email or progress data.

The test establishes connectivity to the public API. It does not exercise a hosted account, Google or Apple sign-in, email delivery, saving, sync or deletion. At the time of capture Google and Apple were disabled and the deletion endpoint was unavailable.

Both private tables reported row-level security enabled. Anonymous reads of each returned HTTP 401. The SQL owner isolation suite uses a disposable PostgreSQL database. The Swift release tests cover OAuth callback parsing, provider URL construction, conflict decisions, offline snapshots and revision checks.

## Hosted two-account test, 26 December 2026

With approval, the integration script created two temporary identities through the hosted admin API without sending mail. Separate sessions wrote profiles and sample progress through the public client API. Reads returned only the owner’s rows. Cross-account profile updates and backup deletes returned no rows. A refreshed session read back the new progress, and reusing a stale revision changed no rows.

Each account invoked the deployed deletion function with its own session. An administrative check confirmed the absence of both Auth identities and their associated profile and backup rows. The test did not need the emergency cleanup path. This run exercised HTTP requests with synthetic data. Verification of email links, OAuth provider callbacks and simultaneous edits from two iPhones is still pending.

The integration script is excluded from release automation. It requires explicit approval for every run against the hosted project.
