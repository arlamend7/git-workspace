# Authentication redesign progress

| Step | Status | Outcome | Verification |
| --- | --- | --- | --- |
| 01 | Verified | Recorded the v0.2.5 source baseline and [functionality audit](full-functionality-audit.md). | Dart analyzer clean. 75 Flutter tests and 7 Python tests passed. Working tree clean before the audit. Commit `761497a`. |
| 02 | Verified | Documented the authentication, identity and catalog requirements in the [provider matrix](authentication-provider-matrix.md). | Reviewed official provider, Git and GCM references. Commit `984b133`. |
| 03 | Partial | Added persistent, non-secret account identity and credential metadata. Existing Git operations continue to use legacy profiles while the resolver is developed. | Analyzer clean. 77 Flutter tests and 7 Python tests passed, including v1 read compatibility, stable IDs, user/resource separation and SSH + API credential round trips. Commit `11df0fe`. |
| 04 | Partial | Generate account labels from verified GitHub profile data or deterministic local metadata. Preserve existing labels and distinguish duplicate account cards. | Analyzer clean. 78 Flutter tests and 7 Python tests passed. Provider-wide identity reconciliation still depends on later adapter work. Commit `344982c`. |
| 05 | Partial | Moved provider-specific authentication choices into the provider registry and added Azure DevOps Server as a separate preset. | Analyzer clean. 80 Flutter tests and 7 Python tests passed. Provider-specific field layouts and live Azure DevOps Server authentication are pending. Commit `7e9f9cd`. |
| 06 | Partial | Force the selected OS-protected store and account namespace during managed Git operations. Remove newly written tokens if profile persistence fails. | Analyzer clean. 82 Flutter tests and 7 Python tests passed. Native protected-store combinations, replacement of an existing token after a persistence failure, and concurrent credential updates need further validation. Commit `4c8f789`. |
| 07 | Partial | The credential form hides the host on hosted services, accepts instance URLs for self-hosted services, obtains GitHub token usernames from the API, and keeps repository probes optional. | Analyzer clean. 83 Flutter tests and 7 Python tests passed. SSH key selection and additional provider sign-in flows are pending. Commit `a66976a`. |
| 08 | Partial | Display each configured credential, distinguish repository API verification from Git reachability, and show applicable account actions. | Analyzer clean. 84 Flutter tests and 7 Python tests passed. Adding and managing multiple credentials in the UI depends on the provider and credential modules still in progress. Commit `9a9c45e`. |
| 09 | Partial | Desktop Setup reports OpenSSH and agent availability independently of Git. The probe discovers the user SSH directory, config presence, supported key types and explicit Git SSH overrides. | Analyzer clean. 85 Flutter tests and 7 Python tests passed. Exercised an executable path with spaces, an unavailable agent and missing SSH with a controlled fixture. Windows OpenSSH and Git for Windows still need native verification. Commit `24de8d4`. [OpenSSH agent exit status](https://man.openbsd.org/ssh-add.1) |

| 10a | Verified | Discover public metadata for local SSH key pairs and agent identities from the SSH form. | Analyzer clean. 87 Flutter tests and 7 Python tests passed. The fixture generated temporary RSA and Ed25519 pairs and confirmed that invalid and orphaned keys are skipped. The widget test caught a rebuild error on lookup, which was fixed and rechecked. Commit `69ebc76`. |

## Checkpoint verification

- Validated formatting across 100 Dart files. The analyzer found no issues. The full suite passed 87 Flutter tests and 7 Python packaging tests.
- Built the isolated web demo in release mode at the Step 09 checkpoint. No site deployment was triggered.
- The macOS debug build stopped while resolving the generated Flutter Swift package. Xcode lacked write access to its DerivedData logs and the local generated package was absent.
- Private provider authentication, native Windows and Linux runs, the final build matrix, installer checksums, and CI for the new commits remain outstanding. These are release gates.
- The changes are local commits on `main`. This checkpoint has no new tag or release.

## Remaining checklist

| Step | Status | Objective |
| --- | --- | --- |
| 10b | Pending | Select a file, an isolated agent identity, or an SSH host alias and persist its reference. |
| 11 | Pending | Implement SSH key generation |
| 12 | Pending | Implement SSH authentication verification |
| 13 | Pending | Implement account-specific SSH execution |
| 14 | Pending | Implement secure HTTPS token authentication |
| 15 | Pending | Implement Git Credential Manager integration |
| 16 | Pending | Implement OAuth lifecycle management |
| 17 | Pending | Complete GitHub authentication |
| 18 | Pending | Implement GitHub Enterprise Server |
| 19 | Pending | Complete GitLab authentication |
| 20 | Pending | Implement GitLab self-managed instances |
| 21 | Pending | Complete Bitbucket Cloud authentication |
| 22 | Pending | Implement Bitbucket Data Center |
| 23 | Pending | Complete Azure DevOps Services authentication |
| 24 | Pending | Implement Azure DevOps Server |
| 25 | Pending | Complete custom Git server support |
| 26 | Pending | Review all provider implementations together |
| 27 | Pending | Implement account identity reconciliation |
| 28 | Pending | Implement default account management |
| 29 | Pending | Implement a centralized credential resolver |
| 30 | Pending | Complete account testing and reauthentication |
| 31 | Pending | Complete credential and account removal |
| 32 | Pending | Implement existing workspace migration |
| 33 | Pending | Complete multi-provider repository discovery |
| 34 | Pending | Review the Repositories screen |
| 35 | Pending | Complete local repository discovery |
| 36 | Pending | Complete remote URL parsing and normalization |
| 37 | Pending | Review the Clone dialog |
| 38 | Pending | Complete clone execution |
| 39 | Pending | Complete existing repository linking |
| 40 | Pending | Review repository action menus |
| 41 | Pending | Review repository credential bindings |
| 42 | Pending | Review the Synchronize dialog |
| 43 | Pending | Review Git fetch |
| 44 | Pending | Review Git pull |
| 45 | Pending | Review branch discovery and branch dialog |
| 46 | Pending | Review branch checkout |
| 47 | Pending | Review branch creation |
| 48 | Pending | Audit additional Git operations |
| 49 | Pending | Complete Git operation concurrency and recovery |
| 50 | Pending | Review Git executable configuration |
| 51 | Pending | Complete Git author configuration |
| 52 | Pending | Review the entire Settings screen |
| 53 | Pending | Review monitored folders and exclusions |
| 54 | Pending | Complete background synchronization |
| 55 | Pending | Review folder, terminal and IDE integration |
| 56 | Pending | Review desktop lifecycle and system tray |
| 57 | Pending | Perform a complete UI and UX review |
| 58 | Pending | Implement consistent error handling |
| 59 | Pending | Perform a security audit |
| 60 | Pending | Perform a performance review |
| 61 | Pending | Update the browser demo |
| 62 | Pending | Review the GitHub Pages website |
| 63 | Pending | Review update checking |
| 64 | Pending | Review GitHub Actions and CI |
| 65 | Pending | Review desktop packaging |
| 66 | Pending | Execute the complete authentication regression matrix |
| 67 | Pending | Execute complete application regression |
| 68 | Pending | Update technical and user documentation |
| 69 | Blocked | Prepare and publish the release |
