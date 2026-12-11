# Settings and startup progress

| Steps | Status | Changes and validation |
| --- | --- | --- |
| 01–03 | Verified | Audited the current Settings and startup code against the HTML, documented the configuration registry, and passed 101 Flutter tests and the discovery benchmark. |
| 04–06, 23, 32, 41 | Partial | Added typed preferences over the existing serialized workspace store. Legacy keys keep their meanings, malformed settings fall back safely, and changing clone destination no longer scans repositories. | 102 Flutter tests passed, including legacy decoding, concurrent writes, account preservation, and appearance. File backups and native validation remain. |
| 07, 15 | Verified | Persist versioned completion alongside the compatibility flag. Skip first run for an established account or registered checkout even if the old flag is missing. | 103 Flutter tests passed, including established and new workspace setup paths. |
| 11, 14, 35a | Partial | Defer repository and scheduler startup until the workspace can render. Honor the startup scan preference while restoring registered checkouts and leaving manual scanning available. | 104 Flutter tests passed. Native launch timing and single-instance verification remain. |
| 37, 40 | Partial | Add live background fetch cadence selection from 5 minutes to 2 hours. Keep opt-in behavior and bound rapid retries to one per failure streak. | 105 Flutter tests passed, including scheduling changes and unaffected timers on unrelated preference writes. Startup fetch, selected repository scope, and metered connection handling remain. |
| 16–20 | Partial | Added first-run Welcome, desktop tools, repository folder preferences, optional background fetch, and a review step. Save preferences and completion together when the user finishes. | 106 Flutter tests passed, including review, back navigation, persistence, optional background fetch, and skipping setup on restart. Native login and automatic updates remain open. |
