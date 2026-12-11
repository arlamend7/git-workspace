import 'package:material_ui/material_ui.dart';

import '../../domains/settings/portable_preferences.dart';
import '../../domains/settings/preferences_files.dart';
import '../../domains/settings/settings_service.dart';

class PortablePreferencesActions extends StatefulWidget {
  const PortablePreferencesActions({
    required this.files,
    required this.settings,
    this.backups,
    this.onDiscoveryChanged,
    super.key,
  });

  final PreferencesFiles files;
  final PreferencesBackups? backups;
  final SettingsService settings;
  final Future<void> Function()? onDiscoveryChanged;

  @override
  State<PortablePreferencesActions> createState() =>
      _PortablePreferencesActionsState();
}

class _PortablePreferencesActionsState
    extends State<PortablePreferencesActions> {
  bool _busy = false;

  Future<void> _operate(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await operation();
    } on FormatException {
      _message('Choose a valid Git Workspace preferences file.');
    } catch (_) {
      _message('Could not complete the preferences operation.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _export() async {
    if (await widget.files.save(PortablePreferences.export(widget.settings))) {
      _message('Preferences exported.');
    }
  }

  Future<void> _import() async {
    final contents = await widget.files.open();
    if (contents == null || !mounted) return;
    await _preview(contents, title: 'Import preferences');
  }

  Future<void> _restore() async {
    final contents = await widget.backups!.latestPreferencesBackup();
    if (!mounted) return;
    if (contents == null) {
      _message('No preference backup is available.');
      return;
    }
    await _preview(contents, title: 'Restore last preference backup');
  }

  Future<void> _preview(String contents, {required String title}) async {
    final archive = PortablePreferences.parse(contents);
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              const Text(
                'These values will replace the corresponding preferences on this device.',
              ),
              for (final entry in archive.preview)
                Text('${entry.label} · ${entry.value}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Apply preferences'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    final discoveryChanged = await archive.apply(
      widget.settings,
      backup: widget.backups?.backupPreferences,
    );
    if (discoveryChanged) await widget.onDiscoveryChanged?.call();
    _message('Preferences applied.');
  }

  Future<void> _reset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset portable preferences'),
        content: const Text(
          'Restore appearance, discovery behavior, and fetch interval to their defaults. '
          'A local backup will be created first. Account and repository data stay in place.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset preferences'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final discoveryChanged = await PortablePreferences.reset(
      widget.settings,
      backup: widget.backups!.backupPreferences,
    );
    if (discoveryChanged) await widget.onDiscoveryChanged?.call();
    _message('Portable preferences reset.');
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        const Text(
          'Transfer appearance, discovery and fetch interval preferences between devices.',
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: _busy ? null : () => _operate(_export),
              child: const Text('Export preferences'),
            ),
            OutlinedButton(
              onPressed: _busy ? null : () => _operate(_import),
              child: const Text('Import preferences'),
            ),
            if (widget.backups != null) ...[
              OutlinedButton(
                onPressed: _busy ? null : () => _operate(_restore),
                child: const Text('Restore last backup'),
              ),
              OutlinedButton(
                onPressed: _busy ? null : () => _operate(_reset),
                child: const Text('Reset portable preferences'),
              ),
            ],
          ],
        ),
      ],
    ),
  );
}
