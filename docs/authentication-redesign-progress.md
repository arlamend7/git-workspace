# Authentication redesign progress

| Step | Outcome | Verification |
| --- | --- | --- |
| 01 | Recorded the v0.2.5 source baseline and [functionality audit](full-functionality-audit.md). | Dart analyzer clean. 75 Flutter tests and 7 Python tests passed. Working tree clean before the audit. Commit `761497a`. |
| 02 | Documented the authentication, identity and catalog requirements in the [provider matrix](authentication-provider-matrix.md). | Reviewed official provider, Git and GCM references. Commit `984b133`. |
| 03 | Added persistent, non-secret account identity and credential metadata. Existing Git operations continue to use legacy profiles while the resolver is developed. | Analyzer clean. 77 Flutter tests and 7 Python tests passed, including v1 read compatibility, stable IDs, user/resource separation and SSH + API credential round trips. Commit `11df0fe`. |
| 04 | Generate account labels from verified GitHub profile data or deterministic local metadata. Preserve existing labels and distinguish duplicate account cards. | Analyzer clean. 78 Flutter tests and 7 Python tests passed. Provider-wide identity reconciliation still depends on later adapter work. Commit `344982c`. |
| 05 | Moved provider-specific authentication choices into the provider registry and added Azure DevOps Server as a separate preset. | Analyzer clean. 80 Flutter tests and 7 Python tests passed. Provider-specific field layouts and live Azure DevOps Server authentication are pending. Commit `7e9f9cd`. |
| 06 | Force the selected OS-protected store and account namespace during managed Git operations. Remove newly written tokens if profile persistence fails. | Analyzer clean. 82 Flutter tests and 7 Python tests passed. Native protected-store combinations, replacement of an existing token after a persistence failure, and concurrent credential updates need further validation. Commit `4c8f789`. |
| 07 | The credential form hides the host on hosted services, accepts instance URLs for self-hosted services, obtains GitHub token usernames from the API, and keeps repository probes optional. | Analyzer clean. 83 Flutter tests and 7 Python tests passed. SSH key selection and additional provider sign-in flows are pending. Commit `a66976a`. |
| 08 | Display each configured credential, distinguish repository API verification from Git reachability, and show applicable account actions. | Analyzer clean. 84 Flutter tests and 7 Python tests passed. Adding and managing multiple credentials in the UI depends on the provider and credential modules still in progress. |

Private provider accounts and fresh Windows, macOS and Linux installations require live validation before a redesign release.
