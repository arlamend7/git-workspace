# Startup lifecycle audit

Desktop `main.dart` constructs the adapters in `desktop_bootstrap.dart`, then starts Flutter. The browser demo uses synthetic repositories and in-memory persistence. Native runners create the initial window before Flutter renders.

The first Flutter frame presents a loading state until `WorkspaceStore.load` completes. The loaded store drives appearance, the desktop setup gate, and workspace navigation. Loading currently fails closed for malformed or unsupported workspace JSON. JSON writes use a temporary file and replacement; backups and cross-process write coordination remain open.

Desktop setup independently checks Git, SSH, GCM and the Linux store. No provider authentication is required during that screen. Completion currently persists a boolean and starts repository refresh and the opt-in fetch scheduler. Existing installations already marked complete bypass setup. Normal startup schedules local and provider refresh without awaiting them, but always requests both. Updates are checked only when requested.

| Runner | Existing lifecycle | Gap |
| --- | --- | --- |
| macOS | Menu-bar actions open Settings, refresh and quit. Reopen restores the window, and the presence of the status item determines last-window termination. | No login registration or lifecycle preference. |
| Windows | Native tray icon, restore and quit. Close hides the window when the tray is available. | No login registration or validated launch modes. |
| Linux | GTK window runner with non-unique application mode. | No tray integration or established single-instance coordination. |
| Browser | Memory-only synthetic data. | OS tools and persistence are outside demo capabilities. |

Disposal releases the router, cancels the background fetch timer, and disposes repositories and the store. Startup coalescing and disposal during pending load need explicit regression coverage. Cold-start timings require a separate reproducible measurement.
