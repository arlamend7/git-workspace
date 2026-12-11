# Settings functionality audit

Baseline `9074c4e`, local `main`, package version 0.2.5+7. The 101 Flutter application tests and discovery benchmark passed.

| Setting | Current implementation | Default | Persistence | Application effect | Issues | Required changes | Test coverage |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Appearance | Three choices | System | `theme` | Updates MaterialApp theme | Invalid strings can throw | Decode centrally using safe defaults | Persistence widget test |
| Monitored folders and exclusions | Picker, removal and editable exclusions | Empty | `roots`, `excludes` | Discovery input | Reads assume schema types | Normalize and validate through the settings service | Folder widget and scanner tests |
| Scan behavior | Recursive, deep, common-folder exclusions | On, off, on | `recursive`, `deepDiscovery`, `skipCommonDiscoveryDirectories` | Local Git traversal | Startup discovery is unconditional | Add a startup opt-out and preserve separate refresh paths | Discovery fixtures |
| Clone destination | Folder picker | Choose at clone time | `cloneDestination` | Initial clone directory | Stored string lacks shared validation and changes initiate repository refresh | Separate clone configuration from scan changes | Clone flow tests |
| Background fetch | Desktop switch | Off | `backgroundFetch` | Timer at 15 minutes and five-minute retry | Interval hardcoded, no individual preferences | Add supported cadence with live rescheduling | Background fetch tests |
| Pull strategy | Read-only | Fast-forward only | Git operation policy | Git integration refuses divergent history | HTML proposes a more ambiguous toggle | Keep policy and document when local changes matter | Local synchronization tests |
| Git executable | Automatic or path with Test and Save | Automatic | `gitExecutable` | Used for future Git processes | Several callers interpret raw paths | Centralize decoding, continue actual validation before save | Setting and desktop setup tests |
| Desktop setup | Existing tool checks, installers and manual paths | Incomplete on new desktop state | `desktopSetupCompleted` | Gates first run | Boolean has no schema version; setup covers tools rather than workspace preferences | Preserve completion and reuse the diagnostic page in onboarding | Setup and installer tests |
| Credential helper and storage | Read-only system helper information, provider selection in Accounts | Provider and system dependent | Accounts and protected OS stores | Applies during authenticated operations | HTML uses static helper values | Use actual capability data for diagnostics and keep individual secrets in account context | Account and authentication tests |
| Terminal and IDE | Settings placeholder, desktop actions use platform defaults and a VS Code command | Platform dependent | None | Folder, terminal and editor actions delegate to adapters | Placeholder contradicts functional launch actions; no detected-tool picker | Expose settings only for adapters with real capabilities | Repository launcher widget tests |
| About | Version build define, manual update check and links | Manual | None | Live release lookup on demand | HTML hardcodes the version; auto checking absent | Preserve build metadata and add automatic behavior only with a real consumer | About version comparisons |
| Login, window, tray and notifications | No settings; some native lifecycle controls exist | Platform dependent | None | Native runner behavior | HTML switches have no equivalent backend | Gate controls on implemented capabilities | Native smoke checks pending |

The HTML uses expandable sections, palette tokens and concise row labels. Its sample paths, applications, credential helper and version are illustrative. The authentication and discovery checkpoints document provider and platform limitations independently.
