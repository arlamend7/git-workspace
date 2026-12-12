import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../domains/settings/release_checks.dart';
import '../../shared/themes/workspace_theme.dart';
import 'compact_settings_controls.dart';
import 'runtime_platform.dart' if (dart.library.io) 'runtime_platform_io.dart';

export '../../domains/settings/release_checks.dart' show LatestWorkspaceRelease;

typedef OpenSupportLink = Future<void> Function(Uri uri);

String workspaceReleaseStatus(String current, String? latest) {
  List<int>? parse(String? value) {
    final match = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)$').firstMatch(value ?? '');
    if (match == null) return null;
    return [for (var i = 1; i <= 3; i++) int.parse(match[i]!)];
  }

  final next = parse(latest);
  if (next == null) return 'No stable release information is available.';
  final installed = parse(current);
  if (installed == null) return 'Latest stable release: $latest.';
  for (var i = 0; i < installed.length; i++) {
    if (next[i] > installed[i]) return 'Update available: $latest.';
    if (next[i] < installed[i]) return 'This build is newer than $latest.';
  }
  return 'You’re up to date.';
}

class AboutSection extends StatefulWidget {
  const AboutSection({
    this.checks,
    this.openSupportLink,
    this.compact = false,
    super.key,
  });

  final ReleaseChecks? checks;
  final bool compact;
  final OpenSupportLink? openSupportLink;

  @override
  State<AboutSection> createState() => _AboutSectionState();
}

class _AboutSectionState extends State<AboutSection> {
  static const _version = String.fromEnvironment('GIT_WORKSPACE_VERSION');
  static const _buildNumber = String.fromEnvironment(
    'GIT_WORKSPACE_BUILD_NUMBER',
  );

  String get _buildLabel => [
    _version.isEmpty ? 'Development build' : 'Version $_version',
    if (_buildNumber.isNotEmpty) 'Build $_buildNumber',
  ].join(' · ');

  Future<void> _copyDiagnostics() async {
    final checks = widget.checks;
    final lastChecked = checks?.lastChecked;
    final report = [
      'Git Workspace',
      _buildLabel,
      runtimePlatform,
      'Last update check: ${lastChecked?.toUtc().toIso8601String() ?? 'none'}',
      if (lastChecked != null)
        'Update check outcome: ${checks!.failed ? 'failed' : 'completed'}',
    ].join('\n');
    try {
      await Clipboard.setData(ClipboardData(text: report));
      if (mounted) _showNotice('Diagnostics copied.');
    } catch (_) {
      if (mounted) _showNotice('Could not copy diagnostics.');
    }
  }

  void _showNotice(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _open(Uri uri) async {
    try {
      await widget.openSupportLink!(uri);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open your browser.')),
        );
      }
    }
  }

  Future<void> _openGitHub(String path) =>
      _open(Uri.https('github.com', '/arlamend7/git-workspace/$path'));

  @override
  Widget build(BuildContext context) => widget.compact
      ? Column(
          spacing: WorkspaceLayout.of(context).xs,
          children: [
            CompactSettingsRow(
              'Version',
              control: Text(
                _buildLabel,
                style: workspaceMono,
                textAlign: TextAlign.end,
              ),
            ),
            CompactSettingsRow(
              'Mode',
              control: Text(
                'Local workspace · Online sync',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.end,
              ),
            ),
          ],
        )
      : ListenableBuilder(
          listenable: Listenable.merge([widget.checks]),
          builder: (context, _) {
            final checks = widget.checks;
            final checked = checks?.lastChecked;
            final locale = MaterialLocalizations.of(context);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  title: const Text('Git Workspace'),
                  subtitle: Text('$_buildLabel\n$runtimePlatform'),
                  trailing: checks == null
                      ? null
                      : OutlinedButton(
                          onPressed: checks.checking ? null : checks.check,
                          child: WorkspaceBusyLabel(
                            'Check for updates',
                            'Checking…',
                            busy: checks.checking,
                          ),
                        ),
                ),
                if (checked != null)
                  ListTile(
                    title: Semantics(
                      liveRegion: true,
                      child: Text(
                        checks!.failed
                            ? 'Could not check for updates. Try again.'
                            : workspaceReleaseStatus(_version, checks.latest),
                      ),
                    ),
                    subtitle: Text(
                      'Last checked ${locale.formatShortDate(checked)} · '
                      '${locale.formatTimeOfDay(TimeOfDay.fromDateTime(checked))}',
                    ),
                  ),
                const ListTile(
                  subtitle: Text(
                    'Workspace metadata and preferences are stored on this device. '
                    'Provider sign-in, hosted repositories, and update checks use the network.',
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _copyDiagnostics,
                        icon: const Icon(Icons.copy_outlined),
                        label: const Text('Copy diagnostics'),
                      ),
                      if (widget.openSupportLink != null) ...[
                        TextButton(
                          onPressed: () => _open(
                            Uri.https('arlamend7.github.io', '/git-workspace/'),
                          ),
                          child: const Text('Project website'),
                        ),
                        TextButton(
                          onPressed: () => _openGitHub(''),
                          child: const Text('Source code'),
                        ),
                        TextButton(
                          onPressed: () => _openGitHub('tree/main/docs'),
                          child: const Text('Documentation'),
                        ),
                        TextButton(
                          onPressed: () => _openGitHub('releases'),
                          child: const Text('Release notes & downloads'),
                        ),
                        TextButton(
                          onPressed: () => _openGitHub('issues'),
                          child: const Text('Get support'),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        );
}
