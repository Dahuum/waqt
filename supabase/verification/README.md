# Awdah account verification

[The hosted connection run](https://github.com/Dahuum/waqt/actions/runs/51859901117) built the Debug app and launched a disposable iPhone simulator. The app requested the single public test title through its own Swift client using the publishable key. It wrote a success marker only after decoding the exact title. The captured [account screen](ios-connection.png) shows this result. This test requires no personal email or progress data.

The test establishes connectivity to the public API. It does not exercise a hosted account, Google or Apple sign-in, email delivery, saving, sync or deletion. At the time of capture Google and Apple were disabled and the deletion endpoint was unavailable.

Both private tables reported row-level security enabled. Anonymous reads of each returned HTTP 401. The SQL owner isolation suite uses a disposable PostgreSQL database. The Swift release tests cover OAuth callback parsing, provider URL construction, conflict decisions, offline snapshots and revision checks.
