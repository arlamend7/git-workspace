import 'package:material_ui/material_ui.dart';

import '../../../../domains/repositories/contracts/repository_discovery.dart';
import '../../../../domains/repositories/models/checkout.dart';
import '../../../../domains/repositories/models/git_failure.dart';
import '../../../../shared/themes/workspace_theme.dart';

class AutoDiscoverDialog extends StatefulWidget {
  const AutoDiscoverDialog({
    required this.scan,
    required this.validate,
    required this.register,
    required this.monitoredFolders,
    required this.excludes,
    required this.knownFolders,
    this.linkOne,
    super.key,
  });

  final ScanCheckoutFolders scan;
  final ValidateCheckout validate;
  final Future<void> Function(List<Checkout>) register;
  final List<String> monitoredFolders;
  final List<String> excludes;
  final Set<String> knownFolders;
  final VoidCallback? linkOne;

  @override
  State<AutoDiscoverDialog> createState() => _AutoDiscoverDialogState();
}

class _AutoDiscoverDialogState extends State<AutoDiscoverDialog> {
  var _scanning = true;
  var _saving = false;
  var _cancelled = false;
  var _stopRequested = false;
  var _checked = 0;
  var _skipped = 0;
  var _known = 0;
  final _elapsed = Stopwatch();
  List<String> _found = [];
  final _selected = <String>{};
  String? _error;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    _elapsed.start();
    try {
      final result = await widget.scan(
        monitoredFolders: widget.monitoredFolders,
        excludes: widget.excludes,
        cancelled: () => _cancelled || _stopRequested || !mounted,
        onProgress: (checked) {
          if (mounted && !_cancelled) setState(() => _checked = checked);
        },
      );
      if (!mounted || _cancelled) return;
      setState(() {
        final unique = result.folders.toSet();
        _known = unique.intersection(widget.knownFolders).length;
        _found = unique.difference(widget.knownFolders).toList();
        _selected.addAll(_found);
        _skipped = result.skipped;
      });
    } on GitFailure catch (error) {
      if (mounted && !_cancelled) setState(() => _error = error.message);
    } catch (_) {
      if (mounted && !_cancelled) {
        setState(() => _error = 'Could not scan for Git repositories.');
      }
    } finally {
      _elapsed.stop();
      if (mounted && !_cancelled) setState(() => _scanning = false);
    }
  }

  Future<void> _link() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final checkouts = <Checkout>[];
    final unavailable = <String>[];
    try {
      for (final folder in _selected) {
        try {
          checkouts.add(await widget.validate(folder));
        } on GitFailure {
          unavailable.add(folder);
        }
      }
      await widget.register(checkouts);
      if (!mounted) return;
      if (unavailable.isEmpty) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          _found.removeWhere(
            (path) => _selected.contains(path) && !unavailable.contains(path),
          );
          _selected.removeWhere((path) => !unavailable.contains(path));
          _error =
              '${unavailable.length} selected folders are no longer valid Git checkouts.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not save the selected repository links.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _close() {
    _cancelled = true;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final layout = WorkspaceLayout.of(context);
    return PopScope(
      canPop: !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _cancelled = true;
      },
      child: AlertDialog(
        title: const Text('Auto-discover repositories'),
        content: SizedBox(
          width: layout.formWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: layout.sm,
            children: [
              if (_scanning || _saving)
                LinearProgressIndicator(
                  semanticsLabel: _saving
                      ? 'Linking repositories'
                      : 'Scanning folders',
                ),
              Text(
                _stopRequested && _scanning
                    ? 'Stopping the scan…'
                    : _scanning
                    ? 'Searching the selected folder and its subfolders. $_checked folders checked.'
                    : _stopRequested
                    ? 'Scan stopped. Review the results found so far.'
                    : _found.isEmpty
                    ? 'No additional Git working trees found.'
                    : 'Select the repositories to link.',
              ),
              if (!_scanning && _error == null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    '${_found.length} available to link · $_known already listed · '
                    '${(_elapsed.elapsedMilliseconds / 1000).toStringAsFixed(1)} s',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (_skipped > 0)
                Text('Skipped $_skipped unreadable or invalid folders.'),
              if (_error case final error?)
                Semantics(liveRegion: true, child: Text(error)),
              if (_found.length > 1)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                            if (_selected.length == _found.length) {
                              _selected.clear();
                            } else {
                              _selected.addAll(_found);
                            }
                          }),
                    child: Text(
                      _selected.length == _found.length
                          ? 'Clear selection'
                          : 'Select all',
                    ),
                  ),
                ),
              if (_found.isNotEmpty)
                SizedBox(
                  height: 220,
                  child: ListView.builder(
                    itemCount: _found.length,
                    itemBuilder: (context, index) {
                      final path = _found[index];
                      return CheckboxListTile(
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                        title: Text(path),
                        value: _selected.contains(path),
                        onChanged: _saving
                            ? null
                            : (checked) => setState(() {
                                if (checked == true) {
                                  _selected.add(path);
                                } else {
                                  _selected.remove(path);
                                }
                              }),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
        actions: [
          if (widget.linkOne != null)
            TextButton(
              onPressed: _saving
                  ? null
                  : () {
                      _close();
                      widget.linkOne!();
                    },
              child: const Text('Link one folder'),
            ),
          TextButton(
            onPressed: _saving ? null : _close,
            child: Text(_scanning ? 'Cancel scan' : 'Close'),
          ),
          if (_scanning)
            OutlinedButton(
              onPressed: _stopRequested
                  ? null
                  : () => setState(() => _stopRequested = true),
              child: const Text('Stop and review'),
            ),
          if (!_scanning && _found.isNotEmpty)
            FilledButton(
              onPressed: _saving || _selected.isEmpty ? null : _link,
              child: const Text('Link selected'),
            ),
        ],
      ),
    );
  }
}
