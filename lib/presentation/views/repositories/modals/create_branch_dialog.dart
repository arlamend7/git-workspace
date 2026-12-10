import 'package:material_ui/material_ui.dart';

import '../../../../domains/repositories/models/branch_ref.dart';
import '../../../../domains/repositories/models/git_failure.dart';
import '../../../../shared/themes/workspace_theme.dart';

class CreateBranchDialog extends StatefulWidget {
  const CreateBranchDialog({
    required this.branches,
    required this.create,
    super.key,
  });

  final List<BranchRef> branches;
  final Future<void> Function(String name, String base, bool checkout) create;

  @override
  State<CreateBranchDialog> createState() => _CreateBranchDialogState();
}

class _CreateBranchDialogState extends State<CreateBranchDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  late String _base =
      widget.branches
          .where((branch) => branch.isCurrent)
          .firstOrNull
          ?.fullName ??
      'HEAD';
  bool _checkout = true;
  bool _busy = false;
  String? _error;

  static final _invalidCharacters = RegExp(r'[\x00-\x20\x7f~^:?*\[\\]');

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String? _validateName(String? value) {
    final name = value ?? '';
    if (name.isEmpty) return 'Enter a branch name.';
    if (name == 'HEAD' ||
        name.startsWith('-') ||
        name.endsWith('.') ||
        name.contains('..') ||
        name.contains('@{') ||
        _invalidCharacters.hasMatch(name) ||
        name
            .split('/')
            .any(
              (part) =>
                  part.isEmpty ||
                  part.startsWith('.') ||
                  part.endsWith('.lock'),
            )) {
      return 'Enter a valid Git branch name.';
    }
    if (widget.branches.any(
      (branch) => branch.remote == null && branch.name == name,
    )) {
      return 'A local branch with this name already exists.';
    }
    return null;
  }

  Future<void> _create() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.create(_name.text, _base, _checkout);
      if (mounted) Navigator.pop(context, true);
    } on GitFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not create the branch.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = WorkspaceLayout.of(context);
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: const Text('Create branch'),
        scrollable: true,
        content: SizedBox(
          width: layout.formWidth,
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _name,
                  style: workspaceMono,
                  autofocus: true,
                  enabled: !_busy,
                  decoration: const InputDecoration(labelText: 'Branch name'),
                  validator: _validateName,
                  onFieldSubmitted: (_) => _create(),
                  onChanged: (_) => setState(() {}),
                ),
                SizedBox(height: layout.sm),
                DropdownButtonFormField<String>(
                  initialValue: _base,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Based on'),
                  items: [
                    const DropdownMenuItem(
                      value: 'HEAD',
                      child: Text('HEAD (current commit)'),
                    ),
                    for (final branch in widget.branches)
                      DropdownMenuItem(
                        value: branch.fullName,
                        child: Text(
                          branch.remote == null
                              ? branch.name
                              : '${branch.remote}/${branch.name} (remote)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) {
                          if (value != null) setState(() => _base = value);
                        },
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Checkout after creating'),
                  value: _checkout,
                  onChanged: _busy
                      ? null
                      : (value) {
                          setState(() => _checkout = value ?? false);
                        },
                ),
                InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Command preview',
                  ),
                  child: Text(
                    'git ${_checkout ? 'switch -c' : 'branch --'} '
                    '${_validateName(_name.text) == null ? _name.text : '<branch-name>'}'
                    '${_checkout ? ' --' : ''} $_base',
                    style: workspaceMono,
                  ),
                ),
                if (_busy)
                  const LinearProgressIndicator(
                    semanticsLabel: 'Creating branch',
                  ),
                if (_error case final error?)
                  Semantics(liveRegion: true, child: Text(error)),
              ],
            ),
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _busy ? null : _create,
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }
}
