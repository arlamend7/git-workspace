# Git Workspace architecture

The application is local-first. The desktop entry point composes the installed Git CLI, the system directory chooser, and local workspace storage. The web entry point creates an in-memory workspace. Constructor injection keeps the same routes and screens testable with fixtures. The layout follows Universal Control's app, routes, presentation, domains, data, and shared responsibilities.

```mermaid
flowchart TD
    Desktop["Desktop entry point"] --> Bootstrap["Desktop bootstrap"]
    Demo["Web entry point"] --> Composition["Workspace dependencies"]
    Bootstrap --> Composition
    Composition --> Routes["Application routes"]
    Composition --> Adapters["File storage and Git CLI adapters"]
    Routes --> UI["Presentation"]
    UI --> Contracts["Domain contracts and services"]
    Adapters --> Contracts
```

## Source ownership

| Location | Responsibility | Current state |
| --- | --- | --- |
| `lib/app/` | Compose account and repository services, inject platform adapters, own startup and disposal | Split from routes, shell, and theme |
| `lib/routes/` | Tabs, account routes, and repository dialog navigation | Separate from app lifetime and UI controls |
| `lib/presentation/` | Shell and context-owned screens, forms, and viewmodels | Shell, Accounts, Repositories, and Git dialogs moved. Settings still live under `features/`. |
| `lib/domains/` | Typed models, contracts, and application rules | Typed account profiles, repository models and Git operation contracts, repository state, and workspace storage have separate ownership. |
| `lib/data/` | JSON mapping, storage implementations, Git subprocesses, provider APIs, and desktop integrations | Account JSON mapping, storage adapters, repository Git adapters, and the shared Git CLI are separate. |
| `lib/shared/` | Theme and helpers proven reusable across contexts | Theme extracted |

New presentation code should receive typed services. Put form orchestration and derived UI state in the owning context. Keep OS APIs, Git commands, and JSON mapping in adapters. Split models, contracts, widgets, and State classes where they have independent responsibilities. Add packages when multiple consumers need a stable shared API. The current Flutter app can keep these boundaries inside one package.

## Worktree operations

- Clone uses a staging directory and registers the checkout after Git completes. Fetch reports each remote's result. Pull uses fast-forward-only Git. Checkout and creation run through the same Git adapter family.
- A shared lock keyed by the Git common directory serializes fetch, pull, checkout, and branch creation within the app process. A post-operation discovery refresh updates the repository list, including when discovery was already running.
- Local Git adapters own command arguments and safe errors. Repository views use domain models and operation contracts. Move transient workflow state from the larger dialogs into context-owned viewmodels as the flows grow. Extract a typed settings service for application preferences and monitored roots.

## Authentication design still to implement

Keep three concerns separate: saved account profiles, commit author configuration, and transport credentials. The current account repository persists profiles and the user's selected authentication method. Git uses the system credential helper or SSH configuration. The current repository menu reports that system configuration.

The target design resolves a remote by normalized host, checkout path, remote name, and configured URL. An explicit checkout-and-remote mapping takes priority over a matching host default. Revalidate the mapping when the remote URL changes. Preserve system Git and SSH as fallback paths. Use the same resolution for fetch, pull, and clone, with GitHub catalog discovery using a provider-specific authentication contract. Account verification should compare the authenticated identity to the saved profile. Persist identifiers and mappings in workspace JSON, and keep managed secrets behind a protected-storage adapter. Removal should clear app-owned bindings and secrets while respecting credentials maintained independently by the user.

## Remaining design work

| Context | Decisions and verification still needed |
| --- | --- |
| Accounts and providers | Define credential ownership and refresh, per-host defaults, account removal, registry discovery pagination and partial failures, and profile-specific clone |
| Repository state | Decide typed snapshot boundaries, refresh cancellation, failure recovery, and reconciliation of catalog results with linked worktrees |
| Settings and local integration | Define preference records and migrations, executable detection, Git author edit and restore behavior, and folder, terminal, and IDE launch adapters |
| Desktop lifecycle | Specify startup, tray ownership, single-instance behavior, opt-in background fetch, backoff, and shutdown during an operation |
| Browser demo | Supply synthetic data and in-memory operations. Cover navigation and reload under the Pages base path. Exercise the demo controls before deploying it publicly. |
| Releases | Decide update-check policy and Windows signing before production. Record Windows 11 clean-machine results before widening platform support. |

The [implementation audit](implementation-audit.md) tracks the concrete coverage and gaps. The [publishing guide](publishing.md) documents build and deployment ownership.

## Repository discovery and hosted links

The desktop scanner validates each Git marker before listing children. Standard discovery stops at validated worktree boundaries and reads registered submodule paths from Git metadata. Explicit roots are independent, and users can enable deep discovery under Settings. Local checkouts retain their own paths even when linked worktrees share a Git common directory.

Hosted matches use normalized remote identities. Registered checkouts retain confirmed matches for unchanged remotes, including when the catalog is unavailable. Discovery stores these links independently of credential assignments. Repository filters consume the current local and hosted relationships without starting a refresh.

The [discovery audit](repository-discovery-audit.md), [benchmark](repository-discovery-benchmarks.md) and [progress checkpoint](repository-discovery-improvements-progress.md) record remaining platform and provider validation.
