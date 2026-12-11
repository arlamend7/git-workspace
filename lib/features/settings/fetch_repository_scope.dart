import 'package:material_ui/material_ui.dart';

import '../../domains/repositories/services/background_fetch.dart';
import '../../domains/repositories/services/repositories.dart';
import '../../domains/settings/app_settings.dart';
import '../../domains/settings/settings_service.dart';

class FetchRepositoryScope extends StatelessWidget {
  const FetchRepositoryScope({
    required this.repositories,
    required this.settings,
    super.key,
  });

  final Repositories repositories;
  final SettingsService settings;

  Future<void> _edit(BuildContext context) async {
    final eligible = repositories.checkouts
        .where(BackgroundFetch.eligible)
        .toList();
    final selected = settings.read(AppSettings.fetchRepositoryPaths).toSet();
    var all = !settings.read(AppSettings.fetchSelectedOnly);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Background fetch repositories'),
          scrollable: true,
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  title: const Text('All available repositories'),
                  value: all,
                  onChanged: (value) => setState(() => all = value),
                ),
                if (!all && eligible.isEmpty)
                  const Text('No available repositories with a remote.'),
                if (!all)
                  for (final checkout in eligible)
                    CheckboxListTile(
                      value: selected.contains(checkout.path),
                      title: Text(checkout.name),
                      subtitle: Text(checkout.path),
                      onChanged: (value) => setState(() {
                        if (value == true) {
                          selected.add(checkout.path);
                        } else {
                          selected.remove(checkout.path);
                        }
                      }),
                    ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    try {
      await settings.edit((draft) {
        draft.write(AppSettings.fetchSelectedOnly, !all);
        draft.write(AppSettings.fetchRepositoryPaths, selected.toList());
      });
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save fetch repositories.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListTile(
    title: const Text('Repositories to fetch'),
    subtitle: Text(
      settings.read(AppSettings.fetchSelectedOnly)
          ? 'Selected available repositories'
          : 'All available repositories',
    ),
    trailing: OutlinedButton(
      onPressed: () => _edit(context),
      child: const Text('Choose repositories'),
    ),
  );
}
