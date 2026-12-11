# Configuration registry

The workspace remains the persistence boundary. Settings are workspace-wide unless otherwise noted. Operating-system integrations require their own capability checks and explicit user consent.

| Key | Type and default | Consumer and validation | Onboarding and migration |
| --- | --- | --- | --- |
| `theme` | system, light, dark; system | Flutter appearance, applied immediately | Optional setup preference. Preserve recognized legacy strings. |
| `interfaceDensity` | comfortable or compact; comfortable | Changes card and row spacing in Accounts and Repositories | Portable through import, export and backups. |
| `startupPage`, `lastOpenedPage` | repositories, accounts or lastOpened; desktop defaults to repositories | Router uses initial page from saved preferences | Established workspaces keep their stored values. |
| `rememberRepositoryFilters`, `repositoryView`, `repositoryCredentialFilters` | Boolean true, optional status filter, and stable credential IDs | Repository filters restore and discard removed credentials | Search text stays in the active session. |
| `roots`, `excludes` | Unique strings; empty | Discovery; ignore malformed and empty entries | Roots optionally picked during setup. Existing entries preserved. |
| `recursive`, `deepDiscovery`, `skipCommonDiscoveryDirectories` | Boolean; true, false, true | Local scanner policy | Advanced Settings. Keep current defaults for absent values. |
| `scanOnStartup` | Boolean; true | Startup local discovery only; manual refresh remains available | Optional setup preference. Preserve prior startup behavior. |
| `cloneDestination` | Optional path | Clone picker default, validated on use | Optional setup preference. Preserve existing destination. |
| `backgroundFetch`, `backgroundFetchMinutes` | Boolean false; 5, 15, 30, 60, 120; 15 | Desktop scheduler, live reschedule | Explicit opt-in during setup; preserve existing enrollment. |
| `fetchOnStartup`, `fetchSelectedOnly`, `fetchRepositoryPaths` | Booleans false, path list empty | Startup and scheduled fetch after local repositories load | Local-only choices. Background fetch must be enabled. |
| `autoRefreshCatalog`, `catalogRefreshMinutes` | Boolean true; interval 30 minutes | Scheduled provider catalog lookup for compatible accounts | Manual refresh remains available. |
| `confirmDirtyPull` | Boolean true | Prompts before pulling into a dirty worktree; fast-forward-only policy applies | Changing the preference affects future pulls. |
| `cloneTransport` | automatic, https or ssh; automatic | Picks a compatible transport for future catalog clones | Manual URLs and explicit credentials retain their chosen transport. |
| `allowSystemCredentials` | Boolean true | Allows system Git credentials for network remotes without a matching profile | An invalid explicit binding stops the operation. |
| `terminalApp`, `editorApp` | Optional detected application IDs; automatic | Repository launchers and Settings | Available desktop apps are detected for the current device. |
| `autoCheckUpdates` | Boolean true | Stable release lookup after startup | Optional setup preference. Update installation is manual. |
| `gitExecutable` | Optional path | Desktop Git adapter; test before replacing | Optional tool setup value. Preserve validated paths. |
| `desktopSetupCompleted`, `onboardingVersion` | Boolean compatibility flag, optional schema number | Startup gate; completion only after successful persistence | Honor previous completion and configured installs. |
| Build version and tool status | Read-only values | About, diagnostics and tool setup | Derive at build time or inspect platform tooling. |

Sign-in startup uses the operating system's registration status. Git Workspace applies it on explicit opt-in in setup or Settings. Local backups and portable exports use an allowlist and exclude paths, secrets, accounts, repository bindings and background fetch consent. Commit author configuration and tool versions are inspected on demand and stay outside portable configuration.
