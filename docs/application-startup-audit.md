# Startup lifecycle audit

Desktop `main.dart` constructs the adapters in `desktop_bootstrap.dart`, then starts Flutter. The browser demo uses synthetic repositories and in-memory persistence. Native runners create the initial window before Flutter renders.

The first Flutter frame presents a loading state until `WorkspaceStore.load` completes. The loaded store drives appearance, the desktop setup gate, and workspace navigation. Loading currently fails closed for malformed or unsupported workspace JSON. JSON writes use a temporary file and replacement; backups and cross-process write coordination remain open.

Desktop setup checks Git, SSH, GCM and the Linux credential store without requiring provider sign-in. Onboarding stages preferences and writes completion with the selected settings. Established installations preserve prior completion and workspaces. Optional OS login registration is applied at finish and rolled back if saving setup fails.

After the workspace renders, local discovery and hosted provider loading start independently. Startup scanning can be disabled while restoring registered checkouts. Background fetch is opt-in and can run after local repositories load. Hosted catalog and stable-update checks use separate preferences. Catalog scheduling runs only on desktop with a supported API adapter.

| Runner | Lifecycle | Remaining validation or capability |
| --- | --- | --- |
| macOS | Menu-bar actions open Settings, refresh, reopen and quit. Login registration uses the native service. | Native sign-in and window behavior require a packaged app and interactive smoke testing. |
| Windows | Named mutex forwards duplicate launches to the running window. A tray icon restores the window, and sign-in startup uses a per-user registration. | Native sign-in, tray, and close behavior require a Windows desktop. |
| Linux | GTK activation presents the existing window through a D-Bus session, and opt-in sign-in startup uses an XDG desktop entry. | Confirm duplicate activation and sign-in startup on a Linux desktop. |
| Browser | In-memory synthetic data and local session preferences. | OS tools, background desktop operations and persistent storage are unavailable. |

Disposal releases the router, cancels scheduled Git fetch and catalog work, and disposes update checks, repositories and the workspace store. A shutdown handshake for active operations and reproducible cold-start measurement remain open.
