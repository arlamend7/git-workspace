# Implementation steps

Give each item its own commit. Test the behavior added by that commit, then run the accumulated suite before proceeding. Use temporary repositories and synthetic accounts for verification.

| Step | Change | Verification |
| --- | --- | --- |
| 01 | Initialize repository and document steps | Inspect tracked files and check staged whitespace |
| 02 | Add the GitHub Pages landing page | Check HTML, embedded art and planned/published release states |
| 03 | Scaffold Flutter desktop and web targets | Analyze, test, and build the web scaffold |
| 04 | Add the app shell and route navigation | Navigate each tab and restore a direct route |
| 05 | Persist application state | Verify round-trip, restart, malformed data and write failures |
| 06 | Add Accounts & Credentials screen | Verify empty and populated layouts with keyboard focus |
| 07 | Add the account editor UI | Verify create/edit routes, cancel, validation and save |
| 08 | Implement secure account authentication and reauthentication | Verify rejection, account identity matching and backend failures |
| 09 | Implement account defaults | Verify host scope, replacement and removal |
| 10 | Add account connection test dialog | Verify success and recoverable failure |
| 11 | Add account removal confirmation | Verify cancellation, mapping cleanup and user-owned secrets |
| 12 | Add Repositories screen | Verify filtering, searching, refresh, empty and error states |
| 13 | Discover local Git worktrees | Verify nested roots, missing roots, linked worktrees and path deduplication |
| 14 | Discover GitHub repositories | Verify pagination, aggregation, authentication and partial failure |
| 15 | Add Clone dialog | Verify destination, host/account compatibility and cancel |
| 16 | Implement clone and registration | Verify successful clone, failure cleanup and pre-existing destinations |
| 16a | Link an existing local repository and match hosted items | Validate the selected Git worktree root and the catalog repository’s host and namespace, then verify the link survives restart |
| 16b | Auto-discover local repositories | Scan available drives and monitored folders recursively, recognize directory and linked-worktree .git markers, and save only selected results |
| 17 | Add repository overflow UI | Verify keyboard use, action reasons and credential visibility only while expanded |
| 18 | Resolve credentials per remote | Verify explicit mappings, host defaults, URL changes and SSH/system fallback |
| 19 | Add Synchronize dialog | Verify fetch/pull modes, effective identities and progress |
| 20 | Implement Git fetch | Verify multiple remotes, partial failure and status refresh |
| 21 | Implement fast-forward-only pull | Verify healthy tracking, missing upstream and divergence |
| 22 | Add Branches dialog | Verify name/source filters and remote/local distinction |
| 23 | Implement branch checkout | Verify local, remote tracking and conflicting local state |
| 24 | Add Create Branch dialog | Verify source selection, name validation and checked-by-default checkout |
| 25 | Implement branch creation | Verify duplicate names, explicit bases and create-only behavior |
| 26 | Add Settings screen | Verify all six sections and keyboard interaction |
| 27 | Implement appearance and preferences | Verify persistence and unsupported capability reporting |
| 28 | Implement monitored folders | Verify targeted changes, exclusions and clone destination |
| 29 | Implement optional background fetch | Verify opt-in, retries and operation serialization |
| 30 | Implement managed Git configuration | Verify executable detection, author edits, restore preview and conflicts |
| 31 | Implement folder, terminal and IDE launch | Verify missing tools, app defaults and paths containing spaces |
| 32 | Add tray menu and window lifecycle | Verify reopen, refresh, settings, exit and duplicate launch on Windows |
| 33 | Add About, release checks and support links | Verify unknown/up-to-date/newer release handling |
| 34 | Add browser demo with isolated data | Verify all browser controls, direct refresh and synthetic data |
| 35 | Add CI verification | Verify suite automation and web artifact |
| 36 | Add Pages and Windows release workflows | Verify Pages paths, complete Windows archive and checksum |
| 37 | Validate native platform support | Verify clean Windows 11 install and document results before macOS/Linux release |
