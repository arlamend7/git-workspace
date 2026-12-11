import 'package:material_ui/material_ui.dart';

import '../../domains/repositories/contracts/repository_launcher.dart';
import '../../domains/repositories/models/git_failure.dart';
import '../../shared/themes/workspace_theme.dart';
import '../../shared/widgets/workspace_dropdown.dart';

class RepositoryIntegrationSetting extends StatefulWidget {
  const RepositoryIntegrationSetting({
    required this.title,
    required this.launchLabel,
    required this.discover,
    required this.target,
    required this.preference,
    required this.onSelect,
    required this.open,
    super.key,
  });

  final String title;
  final String launchLabel;
  final InstalledRepositoryApps discover;
  final RepositoryTarget target;
  final String? preference;
  final ValueChanged<String?> onSelect;
  final Future<void> Function() open;

  @override
  State<RepositoryIntegrationSetting> createState() =>
      _RepositoryIntegrationSettingState();
}

class _RepositoryIntegrationSettingState
    extends State<RepositoryIntegrationSetting> {
  static const _automatic = '';
  late Future<List<RepositoryApp>> _apps = widget.discover(widget.target);
  bool _opening = false;

  Future<void> _open() async {
    setState(() => _opening = true);
    try {
      await widget.open();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is GitFailure
                  ? error.message
                  : 'Could not complete “${widget.launchLabel}”.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  void _recheck() {
    setState(() {
      _apps = widget.discover(widget.target);
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.all(WorkspaceLayout.of(context).md),
    child: FutureBuilder<List<RepositoryApp>>(
      future: _apps,
      builder: (context, snapshot) {
        final apps = snapshot.data ?? const [];
        final checking = snapshot.connectionState != ConnectionState.done;
        final value = widget.preference ?? _automatic;
        final available =
            value == _automatic || apps.any((app) => app.id == value);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WorkspaceDropdown<String>(
              key: ValueKey(value),
              label: widget.title,
              value: value,
              options: {
                _automatic: 'Automatic',
                for (final app in apps) app.id: app.label,
                if (!available) value: 'Previously selected app unavailable',
              },
              onChanged: checking
                  ? null
                  : (id) => widget.onSelect(id == _automatic ? null : id),
            ),
            if (checking)
              const Text('Checking for installed applications…')
            else if (snapshot.hasError)
              const Text('Could not check installed applications.')
            else if (apps.isEmpty)
              const Text('No supported application detected.')
            else if (value == _automatic)
              Text('Detected default: ${apps.first.label}'),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: checking || _opening || apps.isEmpty || !available
                      ? null
                      : _open,
                  child: Text(_opening ? 'Opening…' : widget.launchLabel),
                ),
                TextButton(
                  onPressed: checking ? null : _recheck,
                  child: const Text('Detect again'),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}
