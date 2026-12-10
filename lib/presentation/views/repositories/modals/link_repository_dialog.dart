import 'package:material_ui/material_ui.dart';

import '../../../../domains/repositories/contracts/repository_discovery.dart';
import '../../../../domains/repositories/models/checkout.dart';
import '../../../../domains/repositories/models/git_failure.dart';
import '../../../../features/settings/folders_section.dart';
import '../../../../shared/themes/workspace_theme.dart';

class LinkRepositoryDialog extends StatefulWidget {
  const LinkRepositoryDialog({
    required this.chooseDirectory,
    required this.validate,
    required this.register,
    super.key,
  });

  final ChooseDirectory chooseDirectory;
  final ValidateCheckout validate;
  final Future<void> Function(Checkout) register;

  @override
  State<LinkRepositoryDialog> createState() => _LinkRepositoryDialogState();
}

class _LinkRepositoryDialogState extends State<LinkRepositoryDialog> {
  Checkout? _checkout;
  String? _path;
  String? _error;
  bool _busy = false;
  bool _saving = false;

  Future<void> _choose() async {
    setState(() => _busy = true);
    try {
      final path = await widget.chooseDirectory();
      if (!mounted || path == null) return;
      setState(() {
        _path = path;
        _checkout = null;
        _error = null;
      });
      final checkout = await widget.validate(path);
      if (mounted) setState(() => _checkout = checkout);
    } on GitFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not check the selected folder.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _link(Checkout checkout) async {
    setState(() {
      _busy = true;
      _saving = true;
      _error = null;
    });
    try {
      // The working tree may have moved or changed while the dialog was open.
      await widget.register(await widget.validate(checkout.path));
      if (mounted) Navigator.of(context).pop();
    } on GitFailure catch (error) {
      if (mounted) {
        setState(() {
          _checkout = null;
          _error = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not save the repository link. Try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = WorkspaceLayout.of(context);
    final checkout = _checkout;
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: const Text('Link existing folder'),
        scrollable: true,
        content: SizedBox(
          width: layout.formWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: layout.md,
            children: [
              const Text('Choose the root folder of an existing Git checkout.'),
              OutlinedButton.icon(
                onPressed: _busy ? null : _choose,
                icon: const Icon(Icons.folder_open),
                label: const Text('Choose folder'),
              ),
              if (_path case final path?) SelectableText(path),
              if (_busy)
                LinearProgressIndicator(
                  semanticsLabel: _saving
                      ? 'Linking repository'
                      : 'Checking folder',
                )
              else if (_error case final error?)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                )
              else if (checkout != null)
                Semantics(
                  liveRegion: true,
                  child: Text('Valid Git repository · ${checkout.name}'),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _busy || checkout == null ? null : () => _link(checkout),
            child: const Text('Link repository'),
          ),
        ],
      ),
    );
  }
}
