import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../routes/app_routes.dart';
import '../routes/workspace_tab.dart';
import '../shared/themes/workspace_theme.dart';
import 'workspace_app.dart';
import 'workspace_dependencies.dart';

class WorkspaceAppState extends State<WorkspaceApp> {
  static const _title = kIsWeb ? 'Git Workspace Preview' : 'Git Workspace';

  late final _dependencies = WorkspaceDependencies(
    storage: widget.storage,
    workspaceStore: widget.store,
    readGlobalGitIdentity: widget.readGlobalGitIdentity,
    discovery: widget.discovery,
    hostedAccountAccess: widget.hostedAccountAccess,
    clone: widget.clone,
    chooseDirectory: widget.chooseDirectory,
    latestRelease: widget.latestRelease,
    checkGitExecutable: widget.checkGitExecutable,
    openSupportLink: widget.openSupportLink,
    validateCheckout: widget.validateCheckout,
    scanCheckoutFolders: widget.scanCheckoutFolders,
    launchRepository: widget.launchRepository,
    backgroundFetchAvailable: !widget.demo,
    synchronize: widget.synchronize,
    branches: widget.branches,
  );
  late final _load = _dependencies.initialize();
  WorkspaceNavigation? _activeNavigation;
  WorkspaceNavigation get _navigation =>
      _activeNavigation ??= WorkspaceNavigation(_dependencies);

  static const _desktop = MethodChannel('net.devcom.gitWorkspace/desktop');

  @override
  void initState() {
    super.initState();
    if (widget.nativeDesktopCommands) {
      _desktop.setMethodCallHandler((command) async {
        await _load;
        if (!mounted) return;
        switch (command.method) {
          case 'settings':
            _navigation.router.go(WorkspaceTab.settings.path);
          case 'refresh':
            await _dependencies.repositories.refresh();
          default:
            throw MissingPluginException();
        }
      });
    }
  }

  @override
  void dispose() {
    if (widget.nativeDesktopCommands) _desktop.setMethodCallHandler(null);
    _activeNavigation?.router.dispose();
    _dependencies.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _load,
    builder: (context, loading) {
      if (loading.hasError) {
        return MaterialApp(
          title: _title,
          theme: workspaceTheme(Brightness.light),
          darkTheme: workspaceTheme(Brightness.dark),
          home: const Scaffold(
            body: Center(
              child: Text(
                'Could not load workspace data. Check the app data folder and restart.',
              ),
            ),
          ),
        );
      }
      if (loading.connectionState != ConnectionState.done) {
        return MaterialApp(
          title: _title,
          theme: workspaceTheme(Brightness.light),
          darkTheme: workspaceTheme(Brightness.dark),
          home: const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
        );
      }
      return ListenableBuilder(
        listenable: _dependencies.store,
        builder: (_, _) => _buildApp(),
      );
    },
  );

  Widget _buildApp() => MaterialApp.router(
    title: _title,
    debugShowCheckedModeBanner: false,
    theme: workspaceTheme(Brightness.light),
    darkTheme: workspaceTheme(Brightness.dark),
    themeMode: ThemeMode.values.byName(
      _dependencies.store.get<String>('theme') ?? 'system',
    ),
    builder: widget.demo
        ? (context, child) => Column(
            children: [
              Material(
                color: Theme.of(context).colorScheme.secondaryContainer,
                child: const SizedBox(
                  width: double.infinity,
                  child: Padding(
                    padding: EdgeInsets.all(8),
                    child: Text(
                      'Browser demo · Sample data resets on reload',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
              Expanded(child: child ?? const SizedBox.shrink()),
            ],
          )
        : null,
    routerConfig: _navigation.router.config,
  );
}
