# Configuration registry

The workspace remains the persistence boundary. Settings are workspace-wide unless otherwise noted. Operating-system integrations require their own capability checks and explicit user consent.

| Key | Type and default | Consumer and validation | Onboarding and migration |
| --- | --- | --- | --- |
| `theme` | system, light, dark; system | Flutter appearance, applied immediately | Optional setup preference. Preserve recognized legacy strings. |
| `roots`, `excludes` | Unique strings; empty | Discovery; ignore malformed and empty entries | Roots optionally picked during setup. Existing entries preserved. |
| `recursive`, `deepDiscovery`, `skipCommonDiscoveryDirectories` | Boolean; true, false, true | Local scanner policy | Advanced Settings. Keep current defaults for absent values. |
| `scanOnStartup` | Boolean; true | Startup local discovery only; manual refresh remains available | Optional setup preference. Preserve prior startup behavior. |
| `cloneDestination` | Optional path | Clone picker default, validated on use | Optional setup preference. Preserve existing destination. |
| `backgroundFetch`, `backgroundFetchMinutes` | Boolean false; 5, 15, 30, 60, 120; 15 | Desktop scheduler, live reschedule | Explicit opt-in during setup; preserve existing enrollment. |
| `gitExecutable` | Optional path | Desktop Git adapter; test before replacing | Optional tool setup value. Preserve validated paths. |
| `desktopSetupCompleted`, `onboardingVersion` | Boolean compatibility flag, optional schema number | Startup gate; completion only after successful persistence | Honor previous completion and configured installs. |
| Build version and tool status | Read-only values | About, diagnostics and tool setup | Derive at build time or inspect platform tooling. |

Login registration, language, notifications, custom integrations, and update automation are not stored ahead of working platform or product consumers. Provider credentials, transport binding, and repository-level Git options remain in their existing scoped services. Pull safety remains an operation policy.
