import 'package:material_ui/material_ui.dart';

typedef LatestWorkspaceRelease = Future<String?> Function();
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
  const AboutSection({this.latestRelease, this.openSupportLink, super.key});

  final LatestWorkspaceRelease? latestRelease;
  final OpenSupportLink? openSupportLink;

  @override
  State<AboutSection> createState() => _AboutSectionState();
}

class _AboutSectionState extends State<AboutSection> {
  static const _version = String.fromEnvironment('GIT_WORKSPACE_VERSION');
  bool _checking = false;
  String? _status;

  Future<void> _check() async {
    setState(() => _checking = true);
    String status;
    try {
      status = workspaceReleaseStatus(_version, await widget.latestRelease!());
    } catch (_) {
      status = 'Could not check for updates. Try again.';
    }
    if (mounted) {
      setState(() {
        _checking = false;
        _status = status;
      });
    }
  }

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
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ListTile(
        title: const Text('Git Workspace'),
        subtitle: Text(
          _version.isEmpty ? 'Development build' : 'Version $_version',
        ),
        trailing: widget.latestRelease == null
            ? null
            : OutlinedButton(
                onPressed: _checking ? null : _check,
                child: Text(_checking ? 'Checking…' : 'Check for updates'),
              ),
      ),
      if (_status case final status?)
        ListTile(title: Semantics(liveRegion: true, child: Text(status))),
      if (widget.openSupportLink != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => _open('releases'),
                child: const Text('Release notes'),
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
}
