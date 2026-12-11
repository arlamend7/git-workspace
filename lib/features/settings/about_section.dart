import 'package:material_ui/material_ui.dart';

import '../../domains/settings/release_checks.dart';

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
  const AboutSection({this.checks, this.openSupportLink, super.key});

  final ReleaseChecks? checks;
  final OpenSupportLink? openSupportLink;

  @override
  State<AboutSection> createState() => _AboutSectionState();
}

class _AboutSectionState extends State<AboutSection> {
  static const _version = String.fromEnvironment('GIT_WORKSPACE_VERSION');
  Future<void> _open(String path) async {
    try {
      await widget.openSupportLink!(
        Uri.https('github.com', '/arlamend7/git-workspace/$path'),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open your browser.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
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
            subtitle: Text(
              _version.isEmpty ? 'Development build' : 'Version $_version',
            ),
            trailing: checks == null
                ? null
                : OutlinedButton(
                    onPressed: checks.checking ? null : checks.check,
                    child: Text(
                      checks.checking ? 'Checking…' : 'Check for updates',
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
          if (widget.openSupportLink != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => _open(''),
                    child: const Text('Source code'),
                  ),
                  TextButton(
                    onPressed: () => _open('tree/main/docs'),
                    child: const Text('Documentation'),
                  ),
                  TextButton(
                    onPressed: () => _open('releases'),
                    child: const Text('Release notes & downloads'),
                  ),
                  TextButton(
                    onPressed: () => _open('issues'),
                    child: const Text('Get support'),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );
}
