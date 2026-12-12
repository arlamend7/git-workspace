# Implementation audit

See the [implementation checklist](implementation-steps.md) for acceptance checks. Native packaging and live credential validation require separate smoke tests.

| Steps | Status | Evidence and remaining work |
| --- | --- | --- |
| 01–07 | Implemented | Repository, landing page, Flutter targets, persistent navigation, workspace storage, account list, and account editor. |
| 08 | Partial | GitHub.com HTTPS supports OAuth through Git Credential Manager and managed access tokens through the OS credential store. Explicit SSH key selection, hosted catalogs for other providers, and live GitHub sign-in/SSO validation remain. |
| 09–11 | Implemented for GitHub.com HTTPS | Workspace-scoped per-host defaults, connection test and retry, and confirmed removal are available. Removing a profile clears its workspace defaults and remote bindings and preserves system Git and SSH credentials. |
| 12–14 | Implemented | Local worktree discovery and authenticated GitHub listing are wired into Repositories. Live pagination and organization SSO verification remain. |
| 15–19 | Implemented for GitHub.com HTTPS | Clone can use a compatible saved account. Auto-discover searches accessible folders for Git working trees. The Link action on a clonable row verifies the selected checkout has a matching remote. Fetch and pull use an exact checkout/remote/URL mapping, then the host default. System Git and SSH handle other transports and hosts. A clone-specific account can be assigned to the new checkout's remote from its action menu. |
| 20–28 | Implemented | Fetch, fast-forward-only pull, branch browsing/checkout/creation, appearance settings, monitored folders, exclusions, and clone destination. Folder changes still refresh discovery as a whole. |
| 29 | Implemented | Background fetch is opt-in, retries failures, and uses the same worktree lock as manual operations. |
| 30 | Partial | Settings validates and saves the Git executable used by Git Workspace. Author configuration editing, restore previews, and conflict handling remain. |
| 31 | Implemented | The repository menu opens the system file manager, a platform terminal, and VS Code. Platform-specific behavior needs native smoke tests. |
| 32 | Implemented in runners | macOS menu bar and Windows tray provide reopen, refresh, settings, and quit commands. Windows duplicate launches target the running app. Linux uses the GTK tray when embedded and otherwise closes normally. Native lifecycle verification remains. |
| 33 | Implemented | About shows the installed build, checks the latest stable release, and opens release notes and support. |
| 34 | Implemented locally | The Pages workflow builds a synthetic browser demo with in-memory clone, sync, and branch operations. Hosted deployment and direct-route refresh need verification. |
| 35 | Implemented | CI runs analysis, tests, and the isolated web build. |
| 36–37 | Partial | Pages and all three desktop packaging workflows exist. Verify a public release and complete clean-install smoke tests on Windows 11, macOS on Apple Silicon and Intel, and Linux. |
