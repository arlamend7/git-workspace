import 'package:material_ui/material_ui.dart';

import '../../domains/storage/services/workspace_store.dart';
import '../../shared/themes/workspace_theme.dart';
import '../../shared/widgets/workspace_page.dart';
import '../settings/git_executable_setting.dart';
import 'setup_tools.dart';

class SetupPage extends StatefulWidget {
  const SetupPage({
    required this.tools,
    required this.store,
    this.checkGitExecutable,
    this.complete,
    super.key,
  });

  final SetupTools tools;
  final WorkspaceStore store;
  final CheckGitExecutable? checkGitExecutable;
  final Future<void> Function()? complete;

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  SetupStatus? _status;
  SetupTool? _installing;
  String? _message;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_gitPathChanged);
    _gitPath = widget.store.get<String>('gitExecutable');
    _check();
  }

  String? _gitPath;
  void _gitPathChanged() {
    final path = widget.store.get<String>('gitExecutable');
    if (_gitPath == path) return;
    _gitPath = path;
    _check();
  }

  @override
  void dispose() {
    widget.store.removeListener(_gitPathChanged);
    super.dispose();
  }

  Future<void> _check([SetupTool? install]) async {
    setState(() {
      _busy = true;
      _installing = install;
      _message = null;
    });
    try {
      if (install != null) {
        try {
          await widget.tools.install(install);
        } catch (error) {
          if (mounted && error is StateError) {
            _message = error.message;
          } else if (mounted) {
            _message = 'Installation did not complete. Open the official installer or instructions and recheck.';
          }
        }
      }
      final status = await widget.tools.check();
      if (!mounted) return;
      _status = status;
      if (install != null && status[install] == null && _message == null) {
        _message =
            'The app still cannot find ${install.label}. Finish the installer, then recheck. If you installed Git in a custom location, configure its path below.';
      }
    } catch (_) {
      if (mounted) _message = 'Could not check desktop tools. Try again.';
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _installing = null;
        });
      }
    }
  }

  Future<void> _instructions(SetupTool tool) async {
    try {
      await widget.tools.openInstructions(tool);
      if (mounted) {
        setState(
          () => _message =
              'Follow the official instructions, then return here and recheck.',
        );
      }
    } catch (_) {
      if (mounted) setState(() => _message = 'Could not open the browser.');
    }
  }

  Future<void> _continue() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.complete!();
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _message = 'Could not save setup. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy || widget.complete != null,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Desktop setup'),
        automaticallyImplyLeading: widget.complete == null,
      ),
      body: WorkspacePage(
        children: [
          const WorkspacePageHeading(
            title: 'Set up Git Workspace',
            description:
                'Check the tools for local repositories and GitHub sign-in.',
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_installing case final tool?)
            Text('Installing ${tool.label}… Complete any installer prompts.'),
          if (_status case final status?)
            for (final entry in status.entries)
              Card(
                child: Padding(
                  padding: EdgeInsets.all(WorkspaceLayout.of(context).sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        leading: Icon(
                          entry.value != null
                              ? Icons.check_circle_outline
                              : Icons.info_outline,
                        ),
                        title: Text(entry.key.label),
                        subtitle: Text(
                          '${entry.key.description}\n${entry.value ?? (entry.key == SetupTool.credentialStore ? 'Not configured' : 'Not detected')}',
                        ),
                      ),
                      if (entry.value == null)
                        Padding(
                          padding: EdgeInsets.all(
                            WorkspaceLayout.of(context).xs,
                          ),
                          child: Wrap(
                            alignment: WrapAlignment.end,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (widget.tools.canInstall(entry.key))
                                FilledButton(
                                  onPressed:
                                      _busy ||
                                          (entry.key != SetupTool.git &&
                                              status[SetupTool.git] == null) ||
                                          (entry.key ==
                                                  SetupTool.credentialStore &&
                                              status[SetupTool.manager] == null)
                                      ? null
                                      : () => _check(entry.key),
                                  child: Text(
                                    entry.key == SetupTool.credentialStore
                                        ? 'Configure'
                                        : 'Install',
                                  ),
                                ),
                              OutlinedButton(
                                onPressed: _busy
                                    ? null
                                    : () => _instructions(entry.key),
                                child: Text(
                                  entry.key == SetupTool.credentialStore
                                      ? 'Instructions'
                                      : 'Manual install',
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          if (!_busy)
            if (widget.checkGitExecutable case final check?)
              GitExecutableSetting(store: widget.store, check: check),
          if (_message case final message?)
            Semantics(liveRegion: true, child: Text(message)),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              OutlinedButton(
                onPressed: _busy ? null : () => _check(),
                child: const Text('Recheck'),
              ),
              if (widget.complete != null)
                FilledButton(
                  onPressed: _busy || _status == null ? null : _continue,
                  child: Text(
                    _status?[SetupTool.git] == null
                        ? 'Continue without Git'
                        : 'Continue to workspace',
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
