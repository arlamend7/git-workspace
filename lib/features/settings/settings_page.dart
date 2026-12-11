import 'package:material_ui/material_ui.dart';

import '../../domains/storage/services/workspace_store.dart';
import '../../domains/settings/app_settings.dart';
import '../../domains/settings/settings_service.dart';
import '../../shared/themes/workspace_theme.dart';
import '../../shared/widgets/workspace_dropdown.dart';
import '../../shared/widgets/workspace_page.dart';
import 'about_section.dart';
import 'folders_section.dart';
import 'git_executable_setting.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    required this.store,
    this.chooseDirectory,
    this.latestRelease,
    this.checkGitExecutable,
    this.openSupportLink,
    this.openDesktopSetup,
    this.onFoldersChanged,
    this.onMonitoredRootAdded,
    this.backgroundFetchAvailable = false,
    super.key,
  });
  final WorkspaceStore store;
  final bool backgroundFetchAvailable;
  final ChooseDirectory? chooseDirectory;
  final LatestWorkspaceRelease? latestRelease;
  final CheckGitExecutable? checkGitExecutable;
  final OpenSupportLink? openSupportLink;
  final VoidCallback? openDesktopSetup;
  final Future<void> Function()? onFoldersChanged;
  final Future<void> Function(String root)? onMonitoredRootAdded;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  SettingsService get _settings => SettingsService(widget.store);
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) => WorkspacePage(
      children: [
        const WorkspacePageHeading(
          title: 'Settings',
          description: 'Configure the application, Git, and integrations.',
        ),
        for (final (title, icon) in [
          ('General', Icons.tune),
          ('Repository discovery', Icons.folder_open),
          ('Synchronization', Icons.sync),
          ('Git & Authentication', Icons.key_outlined),
          ('Integrations', Icons.extension_outlined),
          ('About', Icons.info_outline),
        ])
          Card(
            child: ExpansionTile(
              key: PageStorageKey(title),
              initiallyExpanded: title == 'General',
              leading: Icon(icon, size: 18),
              title: Text(title),
              children: [
                if (title == 'General')
                  Padding(
                    padding: EdgeInsets.all(WorkspaceLayout.of(context).md),
                    child: Row(
                      children: [
                        const Expanded(child: Text('Appearance')),
                        const SizedBox(width: 12),
                        Flexible(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 240),
                            child: WorkspaceDropdown<AppAppearance>(
                              key: ValueKey(
                                _settings.read(AppSettings.appearance),
                              ),
                              value: _settings.read(AppSettings.appearance),
                              options: const {
                                AppAppearance.system: 'System',
                                AppAppearance.light: 'Light',
                                AppAppearance.dark: 'Dark',
                              },
                              onChanged: (mode) async {
                                if (mode == null) return;
                                try {
                                  await _settings.write(
                                    AppSettings.appearance,
                                    mode,
                                  );
                                } catch (_) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Could not save appearance.',
                                        ),
                                      ),
                                    );
                                  }
                                }
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (title == 'Repository discovery')
                  FoldersSection(
                    store: widget.store,
                    onChanged: widget.onFoldersChanged ?? () async {},
                    onRootAdded: widget.onMonitoredRootAdded,
                    chooseDirectory: widget.chooseDirectory,
                  )
                else if (title == 'Synchronization') ...[
                  SwitchListTile(
                    title: const Text('Background fetch'),
                    subtitle: Text(
                      widget.backgroundFetchAvailable
                          ? 'Fetch repository updates while Git Workspace is running.'
                          : 'Available in the desktop app.',
                    ),
                    value: _settings.read(AppSettings.backgroundFetch),
                    onChanged: widget.backgroundFetchAvailable
                        ? (enabled) async {
                            try {
                              await _settings.write(
                                AppSettings.backgroundFetch,
                                enabled,
                              );
                            } catch (_) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Could not save background fetch settings.',
                                    ),
                                  ),
                                );
                              }
                            }
                          }
                        : null,
                  ),
                  if (widget.backgroundFetchAvailable &&
                      _settings.read(AppSettings.backgroundFetch))
                    Padding(
                      padding: EdgeInsets.all(WorkspaceLayout.of(context).md),
                      child: WorkspaceDropdown<FetchInterval>(
                        label: 'Fetch interval',
                        key: ValueKey(
                          _settings.read(AppSettings.fetchInterval),
                        ),
                        value: _settings.read(AppSettings.fetchInterval),
                        options: const {
                          FetchInterval.fiveMinutes: 'Every 5 minutes',
                          FetchInterval.fifteenMinutes: 'Every 15 minutes',
                          FetchInterval.thirtyMinutes: 'Every 30 minutes',
                          FetchInterval.oneHour: 'Every hour',
                          FetchInterval.twoHours: 'Every 2 hours',
                        },
                        onChanged: (interval) async {
                          if (interval == null) return;
                          try {
                            await _settings.write(
                              AppSettings.fetchInterval,
                              interval,
                            );
                          } catch (_) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Could not save the fetch interval.',
                                  ),
                                ),
                              );
                            }
                          }
                        },
                      ),
                    ),
                  const ListTile(
                    title: Text('Pull strategy'),
                    trailing: Text('Fast-forward only'),
                  ),
                ] else if (title == 'Git & Authentication') ...[
                  if (widget.openDesktopSetup case final open?)
                    ListTile(
                      title: const Text('Desktop setup'),
                      subtitle: const Text(
                        'Check Git and Git Credential Manager.',
                      ),
                      trailing: OutlinedButton(
                        onPressed: open,
                        child: const Text('Open setup'),
                      ),
                    ),
                  if (widget.checkGitExecutable case final check?)
                    GitExecutableSetting(store: widget.store, check: check),
                  const ListTile(
                    title: Text('Credential helper'),
                    trailing: Text('System Git configuration'),
                  ),
                ] else if (title == 'Integrations')
                  const ListTile(
                    title: Text('Terminal and IDE integrations'),
                    subtitle: Text('No integrations configured.'),
                  )
                else
                  AboutSection(
                    latestRelease: widget.latestRelease,
                    openSupportLink: widget.openSupportLink,
                  ),
              ],
            ),
          ),
      ],
    ),
  );
}
