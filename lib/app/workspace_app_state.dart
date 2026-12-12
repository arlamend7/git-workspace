import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../features/setup/onboarding_page.dart';
import '../domains/settings/app_settings.dart';
import '../domains/settings/settings_service.dart';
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
    discovery: widget.discovery,
    hostedAccountAccess: widget.hostedAccountAccess,
    clone: widget.clone,
    chooseDirectory: widget.chooseDirectory,
    chooseKeyFile: widget.chooseKeyFile,
    latestRelease: widget.latestRelease,
    checkGitExecutable: widget.checkGitExecutable,
    setupTools: widget.setupTools,
    openSupportLink: widget.openSupportLink,
    validateCheckout: widget.validateCheckout,
    scanCheckoutFolders: widget.scanCheckoutFolders,
    launchRepository: widget.launchRepository,
    installedRepositoryApps: widget.installedRepositoryApps,
    preferencesFiles: widget.preferencesFiles,
    loginStartup: widget.loginStartup,
    notifications: widget.notifications,
    chooseCloneDirectory: widget.chooseCloneDirectory,
    backgroundFetchAvailable: !widget.demo,
    systemCredentialPreferenceAvailable: widget.nativeDesktopCommands,
    synchronize: widget.synchronize,
    branches: widget.branches,
  );
  late final _load = _dependencies.initialize();
  WorkspaceNavigation? _activeNavigation;
  bool _startupScheduled = false;
  WorkspaceNavigation get _navigation =>
      _activeNavigation ??= WorkspaceNavigation(_dependencies);

  static const _desktop = MethodChannel('net.devcom.gitWorkspace/desktop');

  @override
  void initState() {
    super.initState();
    if (widget.nativeDesktopCommands) {
      _desktop.setMethodCallHandler((command) async {
        await _load;
        if (!mounted || _dependencies.needsSetup) return;
        switch (command.method) {
          case 'settings':
            _navigation.router.go(WorkspaceTab.settings.path);
          case 'advancedSettings':
            _navigation.router.go('/settings/advanced');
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
        builder: (_, _) => _dependencies.needsSetup
            ? MaterialApp(
                title: _title,
                debugShowCheckedModeBanner: false,
                theme: workspaceTheme(Brightness.light),
                darkTheme: workspaceTheme(Brightness.dark),
                themeMode: _themeMode,
                home: OnboardingPage(
                  tools: _dependencies.setupTools!,
                  store: _dependencies.store,
                  checkGitExecutable: _dependencies.checkGitExecutable,
                  accounts: _dependencies.accounts,
                  hostedAccess: _dependencies.hostedAccountAccess,
                  onAccountSaved: () {
                    if (_dependencies.hostedAccountAccess != null) {
                      unawaited(_dependencies.repositories.refreshHosted());
                    }
                  },
                  chooseDirectory: _dependencies.chooseDirectory,
                  chooseKeyFile: _dependencies.chooseKeyFile,
                  updateChecksAvailable: _dependencies.releaseChecks != null,
                  loginStartup: _dependencies.loginStartup,
                  backgroundFetchAvailable:
                      _dependencies.backgroundFetchAvailable &&
                      _dependencies.synchronize != null,
                  complete: _dependencies.completeSetup,
                ),
              )
            : _buildApp(),
      );
    },
  );

  ThemeMode get _themeMode =>
      switch (SettingsService(_dependencies.store)
          .read(AppSettings.appearance)) {
        AppAppearance.system => ThemeMode.system,
        AppAppearance.light => ThemeMode.light,
        AppAppearance.dark => ThemeMode.dark,
      };

  Widget _buildApp() {
    if (!_startupScheduled) {
      _startupScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _dependencies.startWorkspace();
      });
    }
    final compact =
        SettingsService(_dependencies.store)
            .read(AppSettings.interfaceDensity) ==
        InterfaceDensity.compact;
    return MaterialApp.router(
      title: _title,
      debugShowCheckedModeBanner: false,
      theme: workspaceTheme(Brightness.light, compactLists: compact),
      darkTheme: workspaceTheme(Brightness.dark, compactLists: compact),
      themeMode: _themeMode,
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
}
