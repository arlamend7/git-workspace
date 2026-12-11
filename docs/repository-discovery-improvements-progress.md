# Repository discovery improvements

| Step | Status | Objective and implementation | Verification |
| --- | --- | --- | --- |
| 01 | Verified | [Audited the production discovery, repository, catalog and credential paths](repository-discovery-audit.md). | Baseline passed all 87 Flutter tests. |
| 02 | Verified | Added a [repeatable discovery benchmark](repository-discovery-benchmarks.md) and measured the existing implementation before editing it. | Benchmark passed. 254 visits, 6 Git calls and a median of 96 ms. |
| 03–04 | Verified | Unified traversal and stopped both scan paths at Git-validated boundaries. Invalid markers leave descendants eligible. | 88 Flutter tests passed. The optimized benchmark visited 7 directories and took a median of 35 ms. |
| 05–09 | Partial | Applied explicit exclusions before listing, canonicalized traversal paths, independently processed monitored roots, and reused Git root validation for both marker types. | Tested nested explicit roots, exclusions, a malformed marker and linked worktrees. Configurable default exclusions, deep scanning, submodule enumeration and native Windows junction tests remain. |
| 15–20 | Partial | Indexed the catalog using the existing normalized remote identity, incorporated all matching remote names, and saved normalized relationships on registration without writing credential bindings. | 89 Flutter tests passed. HTTPS and SSH forms, forks, changed remotes, and saved offline links are covered. Provider IDs, full URL equivalences and persistence of late matches remain. |
| 21–23 | Partial | Added credential relationship queries for effective local accounts, system Git/SSH, unassigned checkouts and known hosted access. Individual matches are limited to credentials identifiable by the current resolver. | 90 Flutter tests passed. Verified that explicit assignment overrides a host default, hosted access is independent, and removed accounts lose their relationships. |
| 24–25, 37 | Partial | Added a Repositories credential menu with multi-selection, stable identities, account labels, live removal, and filtered status counts. | 91 Flutter tests passed. Widget coverage exercises a dark theme, downloaded and clonable results, OR selection, text search, and no rescan. Native layout and individual multi-credential access evidence remain. |
| 27a | Verified | Credential save, remove and verification refresh the hosted catalog without requesting another filesystem scan. | 92 Flutter tests passed, including an authentication refresh with a local scanner that rejects requests. |
| 05, 07, 34 | Partial | Added optional deep discovery and configurable common directory exclusions. Explicit roots override automatic names, while user exclusions remain authoritative. | 93 Flutter tests passed. Verified standard and deep traversal, explicit roots overriding a default, and explicit exclusions taking precedence. |
| 07b, 09–10 | Partial | Discover initialized submodules through declared paths and verified Git index entries without enumerating ordinary worktree contents. | 94 Flutter tests passed, including a real local submodule, exclusions, and non-gitlink metadata. Repository kinds are not exposed as separate fields. [Git config output format](https://git-scm.com/docs/git-config) |
| 15b | Partial | Recognize GitHub's SSH port 443 endpoint and the current Azure DevOps Services SSH form as their documented HTTPS repository identities. Reject drive-letter paths and retain nondefault ports where relevant. | 95 Flutter tests passed. Legacy Azure domains and self-hosted aliases are outside this mapping. [GitHub SSH endpoint](https://docs.github.com/en/authentication/troubleshooting-ssh/using-ssh-over-the-https-port) · [Azure Repos SSH URLs](https://learn.microsoft.com/en-us/azure/devops/repos/git/use-ssh-keys-to-authenticate) |
| 20b | Verified | Reconcile registered matches after local and hosted refreshes. Persist new exact matches, keep unchanged saved matches when the catalog is unavailable, and invalidate changed remote identities. | 96 Flutter tests passed, including a hosted catalog arriving after registration. |
| 27b | Verified | Adding a monitored root scans just that root after the initial local snapshot. Merge by local checkout path and serialize against an active refresh. | 97 Flutter tests passed. The test checks the actual requested roots and preserves the previous checkout. |
| 27c, 29 | Partial | Fetch, pull, branch changes and background fetch revalidate the affected checkouts on desktop, using the existing validator. An inaccessible path leaves registration and credential bindings recoverable. | 98 Flutter tests passed. The targeted Git-operation test verifies that unrelated checkouts are retained and full discovery is not invoked. |
| 26a | Partial | Reuse a clonable snapshot across repeated UI queries and invalidate it on catalog or checkout changes. Persist only confirmed hosted relationships. | 99 Flutter tests passed. The snapshot test verifies both invalidation paths. A versioned disk cache of validation metadata is pending. |
| 10–12 | Partial | Record checkout kind and Git directory identities, while preserving separate local paths for linked worktrees. Bare repositories remain outside working-tree views. | 100 Flutter tests passed, including separate Git directories, linked worktrees, initialized submodules, and rejecting bare repositories as checkouts. Push URLs and lazy status extraction remain pending. |
| 30–31 | Partial | Keep Git validation sequential and stop scheduling marker, index or checkout work after cancellation. The scanner returns only completed candidates for review. | 101 Flutter tests passed. A live fixture cancels during the second Git validation and then restarts successfully. Running subprocesses drain instead of being terminated. |
| 32–33 | Partial | Distinguish stopped scans, count new and previously listed folders, show elapsed time, discard duplicate result paths, and retain confirmation before registration. | 101 application tests and the benchmark fixture passed. The widget test confirms that duplicates and already listed paths do not become registration candidates. Hosted metadata is shown on registered repository actions rather than on unvalidated scan rows. |
| 30b | Verified | Stream directory entries depth-first so ordinary child traversal does not queue the entire breadth of a directory tree; close open streams when stopping. | 101 application tests and the benchmark fixture passed. Directory streaming retains the same 7-visit result. |

## Verification checkpoint

- Formatting is scoped to the project and benchmark fixture. Static analysis found no issues.
- 101 Flutter application tests and the independent benchmark fixture passed. All 7 Python packaging tests passed.
- The isolated browser demo built in release mode, including a successful Wasm dry run. The native scanner is not part of the browser demo.
- The local Git fixtures ran on macOS. Windows junction, Linux filesystem and live provider smoke tests still need representative environments.
- No deployment or release tag was created.

## Remaining work

| Steps | Status | Remaining verification or implementation |
| --- | --- | --- |
| 06, 12–14, 39 | Partial | Verify native path alias behavior, collect explicit push URLs where needed, and carry stable hosted provider IDs where adapters support them. |
| 11, 26, 28 | Partial | Implement versioned disk cache, lazy expensive metadata updates and bounded native filesystem watchers with platform fallback. |
| 21–25, 37 | Partial | Establish reliable per-credential catalog access and validation state through the upstream multi-credential resolver. Current exact credential matches are limited to identifiable profiles. |
| 27, 29 | Partial | Reconcile removed roots without rescanning unrelated roots, and model moved, deleted and temporarily unavailable checkouts separately. |
| 31–34 | Partial | Add verified hosted metadata to candidate previews and complete configuration and native interaction verification. |
| 35–36, 38 | Verified for current scope | Existing operation regressions and the reproducible before/after comparison passed. |
| 40–42 | Partial | The browser demo compiles and the local regression suite passes. Dedicated demo credential fixtures and native/provider release gates remain. |

## Implementation commits

- `55b68fc` Audit repository discovery before changing traversal
- `b78f5e3` Measure baseline repository scanning performance
- `f258db2` Stop directory discovery at validated Git worktrees
- `5564acb` Link local remotes to exact indexed catalog matches
- `36497cb` Show matched hosted remotes in repository actions
- `db6d836` Resolve credential relationships for repository filtering
- `81e7faf` Filter Repositories by account and credential relationships
- `c70799c` Refresh hosted repositories without rescanning local folders
- `eeb4e0e` Make nested scanning and common exclusions configurable
- `fc5a12a` Discover initialized submodules from Git metadata
- `c62a9b5` Match documented GitHub and Azure transport endpoints
- `c1f64b6` Save late hosted matches during reconciliation
- `c208815` Scan newly monitored roots without a full refresh
- `ad76210` Refresh affected checkouts after Git operations
- `5cd4fb2` Reuse the clonable snapshot until repository data changes
- `28ade7b` Classify checkout metadata without conflating worktrees
- `ea347d0` Stop scheduling repository checks promptly on cancellation
- `e774d03` Summarize confirmed Auto-discover candidates
- `749473c` Stream directory traversal without buffering wide trees
