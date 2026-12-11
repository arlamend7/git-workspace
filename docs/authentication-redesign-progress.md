# Authentication redesign progress

| Step | Outcome | Verification |
| --- | --- | --- |
| 01 | Recorded the v0.2.5 source baseline and [functionality audit](full-functionality-audit.md). | Dart analyzer clean. 75 Flutter tests and 7 Python tests passed. Working tree clean before the audit. Commit `761497a`. |
| 02 | Documented the authentication, identity and catalog requirements in the [provider matrix](authentication-provider-matrix.md). | Reviewed official provider, Git and GCM references. Commit `984b133`. |
| 03 | Added persistent, non-secret account identity and credential metadata. Existing Git operations continue to use legacy profiles while the resolver is developed. | Analyzer clean. 77 Flutter tests and 7 Python tests passed, including v1 read compatibility, stable IDs, user/resource separation and SSH + API credential round trips. Commit `11df0fe`. |
| 04 | Generate account labels from verified GitHub profile data or deterministic local metadata. Preserve existing labels and distinguish duplicate account cards. | Analyzer clean. 78 Flutter tests and 7 Python tests passed. Provider-wide identity reconciliation still depends on later adapter work. Commit `344982c`. |
| 05 | Moved provider-specific authentication choices into the provider registry and added Azure DevOps Server as a separate preset. | Analyzer clean. 80 Flutter tests and 7 Python tests passed. Provider-specific field layouts and live Azure DevOps Server authentication are pending. |

Private provider accounts and fresh Windows, macOS and Linux installations require live validation before a redesign release.
