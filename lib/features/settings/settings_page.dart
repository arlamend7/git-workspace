import '../../domains/settings/login_startup.dart';
import '../../domains/settings/preferences_files.dart';

import 'package:material_ui/material_ui.dart';

import '../../domains/repositories/contracts/repository_launcher.dart';
import '../../domains/repositories/services/repositories.dart';
import '../../domains/settings/app_settings.dart';
import '../../domains/settings/git_diagnostics.dart';
import '../../domains/settings/settings_service.dart';
import '../../domains/settings/release_checks.dart';
import '../../domains/storage/contracts/workspace_storage.dart';
import '../../domains/storage/services/workspace_store.dart';
import '../../shared/themes/workspace_theme.dart';
import '../../shared/widgets/workspace_dropdown.dart';
import '../../shared/widgets/workspace_page.dart';
import 'about_section.dart';
import 'folders_section.dart';
import 'fetch_repository_scope.dart';
import 'git_executable_setting.dart';
import 'git_diagnostics_setting.dart';
import 'login_startup_setting.dart';
import 'portable_preferences_actions.dart';
import 'repository_integration_setting.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    required this.store,
    this.repositories,
    this.chooseDirectory,
    this.releaseChecks,
    this.checkGitExecutable,
    this.gitDiagnostics,
    this.openSupportLink,
    this.openDesktopSetup,
    this.onFoldersChanged,
    this.onMonitoredRootAdded,
    this.onRefreshCatalog,
    this.launchRepository,
    this.installedRepositoryApps,
    this.preferencesFiles,
    this.loginStartup,
    this.defaultStartupPage = StartupPage.repositories,
    this.backgroundFetchAvailable = false,
    this.catalogSchedulingAvailable = false,
    this.dirtyPullConfirmationAvailable = false,
    this.systemCredentialPreferenceAvailable = false,
    super.key,
  });

  final WorkspaceStore store;
  final Repositories? repositories;
  final bool backgroundFetchAvailable;
  final bool catalogSchedulingAvailable;
  final bool dirtyPullConfirmationAvailable;
  final bool systemCredentialPreferenceAvailable;
  final ChooseDirectory? chooseDirectory;
  final ReleaseChecks? releaseChecks;
  final CheckGitExecutable? checkGitExecutable;
  final GitDiagnostics? gitDiagnostics;
  final OpenSupportLink? openSupportLink;
  final VoidCallback? openDesktopSetup;
  final Future<void> Function()? onFoldersChanged;
  final Future<void> Function(String root)? onMonitoredRootAdded;
  final Future<void> Function()? onRefreshCatalog;
  final RepositoryLauncher? launchRepository;
  final InstalledRepositoryApps? installedRepositoryApps;
  final PreferencesFiles? preferencesFiles;
  final LoginStartup? loginStartup;
  final StartupPage defaultStartupPage;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  SettingsService get _settings => SettingsService(widget.store);
  String? _activity;

  Future<void> _save<T>(Setting<T> setting, T value) async {
    try {
      await _settings.write(setting, value);
    } catch (_) {
      _showError('Could not save the preference. Try again.');
    }
  }

  Future<void> _rememberRepositoryFilters(bool value) async {
    try {
      await _settings.edit((draft) {
        draft.write(AppSettings.rememberRepositoryFilters, value);
        if (!value) {
          draft.write(AppSettings.repositoryView, null);
          draft.write(AppSettings.repositoryCredentialFilters, <String>[]);
        }
      });
    } catch (_) {
      _showError('Could not save the repository filter preference.');
    }
  }

  Future<void> _setStartupPage(StartupPage page) async {
    try {
      await _settings.edit((draft) {
        draft.write(AppSettings.startupPage, page);
        if (page == StartupPage.lastOpened) {
          draft.write(AppSettings.lastOpenedPage, RememberedPage.settings);
        }
      });
    } catch (_) {
      _showError('Could not save the startup page.');
    }
  }

  Future<void> _run(String label, Future<void> Function() work) async {
    if (_activity != null) return;
    setState(() => _activity = label);
    try {
      await work();
    } catch (_) {
      _showError('Could not complete “$label”. Try again.');
    } finally {
      if (mounted) setState(() => _activity = null);
    }
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Widget _action(String label, Future<void> Function() work) => OutlinedButton(
    onPressed: _activity == null ? () => _run(label, work) : null,
    child: WorkspaceBusyLabel(label, 'Working…', busy: _activity == label),
  );

  Widget _section(
    String title,
    IconData icon,
    List<Widget> children, {
    bool expanded = false,
  }) => Card(
    child: ExpansionTile(
      key: PageStorageKey(title),
      initiallyExpanded: expanded,
      leading: Icon(icon, size: 18),
      title: Text(title),
      children: children,
    ),
  );

  Widget _appearanceChoice<T>(
    BuildContext context, {
    required Setting<T> setting,
    required Map<T, String> options,
    required String label,
  }) => Padding(
    padding: EdgeInsets.all(WorkspaceLayout.of(context).md),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        const SizedBox(width: 12),
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240),
            child: WorkspaceDropdown<T>(
              key: ValueKey(_settings.read(setting)),
              value: _settings.read(setting),
              options: options,
              onChanged: (value) {
                if (value != null) _save(setting, value);
              },
            ),
          ),
        ),
      ],
    ),
  );

  Widget _backgroundFetch(BuildContext context) => Column(
    children: [
      if (widget.backgroundFetchAvailable) ...[
        SwitchListTile(
          title: const Text('Background fetch'),
          subtitle: const Text(
            'Check remotes for changes while Git Workspace runs.',
          ),
          value: _settings.read(AppSettings.backgroundFetch),
          onChanged: (value) => _save(AppSettings.backgroundFetch, value),
        ),
        if (_settings.read(AppSettings.backgroundFetch)) ...[
          Padding(
            padding: EdgeInsets.all(WorkspaceLayout.of(context).md),
            child: WorkspaceDropdown<FetchInterval>(
              label: 'Fetch interval',
              key: ValueKey(_settings.read(AppSettings.fetchInterval)),
              value: _settings.read(AppSettings.fetchInterval),
              options: const {
                FetchInterval.fiveMinutes: 'Every 5 minutes',
                FetchInterval.fifteenMinutes: 'Every 15 minutes',
                FetchInterval.thirtyMinutes: 'Every 30 minutes',
                FetchInterval.oneHour: 'Every hour',
                FetchInterval.twoHours: 'Every 2 hours',
              },
              onChanged: (value) {
                if (value != null) _save(AppSettings.fetchInterval, value);
              },
            ),
          ),
          SwitchListTile(
            title: const Text('Fetch on startup'),
            subtitle: const Text(
              'Fetches after local repositories are loaded.',
            ),
            value: _settings.read(AppSettings.fetchOnStartup),
            onChanged: (value) => _save(AppSettings.fetchOnStartup, value),
          ),
          if (widget.repositories case final repositories?)
            FetchRepositoryScope(
              repositories: repositories,
              settings: _settings,
            ),
        ],
      ],
      const ListTile(
        title: Text('Pull strategy'),
        trailing: Text('Fast-forward only'),
      ),
      if (widget.dirtyPullConfirmationAvailable)
        SwitchListTile(
          title: const Text('Confirm pull when there are local changes'),
          value: _settings.read(AppSettings.confirmDirtyPull),
          onChanged: (value) => _save(AppSettings.confirmDirtyPull, value),
        ),
      if (widget.catalogSchedulingAvailable) ...[
        SwitchListTile(
          title: const Text('Automatically refresh hosted catalogs'),
          value: _settings.read(AppSettings.autoRefreshCatalog),
          onChanged: (value) => _save(AppSettings.autoRefreshCatalog, value),
        ),
        if (_settings.read(AppSettings.autoRefreshCatalog))
          Padding(
            padding: EdgeInsets.all(WorkspaceLayout.of(context).md),
            child: WorkspaceDropdown<FetchInterval>(
              label: 'Catalog refresh interval',
              key: ValueKey((
                'catalog',
                _settings.read(AppSettings.catalogInterval),
              )),
              value: _settings.read(AppSettings.catalogInterval),
              options: {
                for (final interval in FetchInterval.values)
                  interval: 'Every ${interval.minutes} minutes',
              },
              onChanged: (value) {
                if (value != null) _save(AppSettings.catalogInterval, value);
              },
            ),
          ),
      ],
      if (widget.onRefreshCatalog case final refresh?)
        ListTile(
          title: const Text('Hosted repositories'),
          subtitle: const Text(
            'Check connected providers for changes to your catalog.',
          ),
          trailing: _action('Refresh catalog', refresh),
        ),
    ],
  );

  Future<void> _launchFromPicker(RepositoryTarget target) async {
    final path = await widget.chooseDirectory!();
    if (mounted && path != null) await widget.launchRepository!(path, target);
  }

  Widget _integration(
    RepositoryTarget target,
    Setting<String?> setting,
    String title,
    String launchLabel,
  ) {
    final discover = widget.installedRepositoryApps;
    if (discover == null) {
      return ListTile(
        title: Text(title),
        trailing: _action(launchLabel, () => _launchFromPicker(target)),
      );
    }
    return RepositoryIntegrationSetting(
      title: title,
      launchLabel: launchLabel,
      discover: discover,
      target: target,
      preference: _settings.read(setting),
      onSelect: (id) => _save(setting, id),
      open: () => _launchFromPicker(target),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) => WorkspacePage(
      children: [
        const WorkspacePageHeading(
          title: 'Settings',
          description: 'Configure Git Workspace for this device.',
        ),
        _section('General & Appearance', Icons.tune, [
          _appearanceChoice(
            context,
            setting: AppSettings.appearance,
            label: 'Appearance',
            options: const {
              AppAppearance.system: 'System',
              AppAppearance.light: 'Light',
              AppAppearance.dark: 'Dark',
            },
          ),
          _appearanceChoice(
            context,
            setting: AppSettings.interfaceDensity,
            label: 'Interface density',
            options: const {
              InterfaceDensity.comfortable: 'Comfortable',
              InterfaceDensity.compact: 'Compact',
            },
          ),
        ], expanded: true),
        _section('Startup & Background', Icons.power_settings_new, [
          if (widget.loginStartup case final service?)
            LoginStartupSetting(service: service),
          Padding(
            padding: EdgeInsets.all(WorkspaceLayout.of(context).md),
            child: WorkspaceDropdown<StartupPage>(
              key: ValueKey(_settings.read(AppSettings.startupPage)),
              label: 'Open on startup',
              value:
                  _settings.read(AppSettings.startupPage) ??
                  widget.defaultStartupPage,
              options: const {
                StartupPage.repositories: 'Repositories',
                StartupPage.accounts: 'Accounts',
                StartupPage.lastOpened: 'Last opened page',
              },
              onChanged: (value) {
                if (value != null) _setStartupPage(value);
              },
            ),
          ),
          SwitchListTile(
            title: const Text('Remember repository filters'),
            value: _settings.read(AppSettings.rememberRepositoryFilters),
            onChanged: _rememberRepositoryFilters,
          ),
          SwitchListTile(
            title: const Text('Scan monitored folders on startup'),
            subtitle: const Text(
              'Registered checkouts are restored either way.',
            ),
            value: _settings.read(AppSettings.scanOnStartup),
            onChanged: (value) => _save(AppSettings.scanOnStartup, value),
          ),
        ]),
        _section('Repository Discovery', Icons.folder_open, [
          FoldersSection(
            store: widget.store,
            onChanged: widget.onFoldersChanged ?? () async {},
            onRootAdded: widget.onMonitoredRootAdded,
            chooseDirectory: widget.chooseDirectory,
          ),
          if (widget.onFoldersChanged case final scan?)
            ListTile(
              title: const Text('Monitored folders'),
              trailing: _action('Scan now', scan),
            ),
        ]),
        _section('Synchronization', Icons.sync, [_backgroundFetch(context)]),
        _section('Git & Authentication', Icons.key_outlined, [
          if (widget.openDesktopSetup case final open?)
            ListTile(
              title: const Text('Desktop setup'),
              subtitle: const Text(
                'Check Git, OpenSSH and Git Credential Manager.',
              ),
              trailing: OutlinedButton(
                onPressed: open,
                child: const Text('Open setup'),
              ),
            ),
          if (widget.checkGitExecutable case final check?)
            GitExecutableSetting(store: widget.store, check: check),
          if (widget.gitDiagnostics case final diagnostics?)
            GitDiagnosticsSetting(
              diagnostics: diagnostics,
              chooseDirectory: widget.chooseDirectory,
            ),
          if (widget.systemCredentialPreferenceAvailable)
            Padding(
              padding: EdgeInsets.all(WorkspaceLayout.of(context).md),
              child: WorkspaceDropdown<CloneTransport>(
                key: ValueKey(_settings.read(AppSettings.cloneTransport)),
                label: 'Preferred clone transport',
                value: _settings.read(AppSettings.cloneTransport),
                options: const {
                  CloneTransport.automatic: 'Automatic',
                  CloneTransport.https: 'HTTPS',
                  CloneTransport.ssh: 'SSH',
                },
                onChanged: (value) {
                  if (value != null) _save(AppSettings.cloneTransport, value);
                },
              ),
            ),
          if (widget.systemCredentialPreferenceAvailable)
            SwitchListTile(
              title: const Text(
                'Allow system credentials for unassigned remotes',
              ),
              subtitle: const Text(
                'Applies when no matching workspace credential is available.',
              ),
              value: _settings.read(AppSettings.allowSystemCredentials),
              onChanged: (value) =>
                  _save(AppSettings.allowSystemCredentials, value),
            ),
          const ListTile(
            title: Text('Credential management'),
            subtitle: Text(
              'Manage provider accounts and sign-in methods in Accounts.',
            ),
          ),
        ]),
        _section('Integrations', Icons.extension_outlined, [
          if (widget.chooseDirectory != null &&
              widget.launchRepository != null) ...[
            _integration(
              RepositoryTarget.terminal,
              AppSettings.terminalApp,
              'Default terminal',
              'Open terminal',
            ),
            _integration(
              RepositoryTarget.editor,
              AppSettings.editorApp,
              'Default editor',
              'Open editor',
            ),
          ] else
            const ListTile(
              title: Text(
                'Terminal and editor launch are available on desktop.',
              ),
            ),
        ]),
        _section('Data & Privacy', Icons.shield_outlined, [
          if (widget.store.storage case final LocalWorkspaceStorage storage)
            ListTile(
              title: const Text('Workspace folder'),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(storage.workspaceDirectory),
                  const Text(
                    'Contains preferences, repository links, account profiles and preference backups. '
                    'Managed secrets use operating system credential storage.',
                  ),
                ],
              ),
              trailing: widget.launchRepository == null
                  ? null
                  : _action(
                      'Open folder',
                      () => widget.launchRepository!(
                        storage.workspaceDirectory,
                        RepositoryTarget.folder,
                      ),
                    ),
            )
          else
            const ListTile(
              title: Text('Workspace storage'),
              subtitle: Text('In memory for this session'),
            ),
          if (widget.repositories case final repositories?)
            ListTile(
              title: const Text('Repository cache'),
              subtitle: const Text(
                'Discard current repository details and load them again when needed.',
              ),
              trailing: _action('Clear cache', repositories.clearCache),
            ),
          if (widget.preferencesFiles case final files?)
            PortablePreferencesActions(
              files: files,
              backups: switch (widget.store.storage) {
                final PreferencesBackups backups => backups,
                _ => null,
              },
              settings: _settings,
              onDiscoveryChanged: widget.onFoldersChanged,
            ),
        ]),
        _section('About & Updates', Icons.info_outline, [
          if (widget.releaseChecks != null)
            SwitchListTile(
              title: const Text('Check for updates on startup'),
              subtitle: const Text(
                'Checks stable releases. Installation is manual.',
              ),
              value: _settings.read(AppSettings.autoCheckUpdates),
              onChanged: (value) => _save(AppSettings.autoCheckUpdates, value),
            ),
          AboutSection(
            checks: widget.releaseChecks,
            openSupportLink: widget.openSupportLink,
          ),
        ]),
      ],
    ),
  );
}
