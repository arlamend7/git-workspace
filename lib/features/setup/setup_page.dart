import 'package:material_ui/material_ui.dart';

import '../../domains/storage/services/workspace_store.dart';
import '../../domains/settings/app_settings.dart';
import '../../domains/settings/settings_service.dart';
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
    this.back,
    this.stepper,
    super.key,
  });

  final SetupTools tools;
  final WorkspaceStore store;
  final CheckGitExecutable? checkGitExecutable;
  final Future<void> Function()? complete;
  final VoidCallback? back;

  /// Optional progress indicator shown above the page heading.
  final Widget? stepper;

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  SetupStatus? _status;
  SetupTool? _installing;
  String? _message;
  bool _messageIsError = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_gitPathChanged);
    _gitPath = SettingsService(widget.store).read(AppSettings.gitExecutable);
    _check();
  }

  String? _gitPath;
  void _gitPathChanged() {
    final path = SettingsService(widget.store).read(AppSettings.gitExecutable);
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
      _messageIsError = true;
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
        setState(() {
          _messageIsError = false;
          _message =
              'Follow the official instructions, then return here and recheck.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _messageIsError = true;
          _message = 'Could not open the browser.';
        });
      }
    }
  }

  Future<void> _continue() async {
    setState(() {
      _busy = true;
      _message = null;
      _messageIsError = true;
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final layout = WorkspaceLayout.of(context);
    return PopScope(
      canPop: !_busy || widget.complete != null,
      child: Scaffold(
        appBar: SetupAppBar(showBack: widget.complete == null),
        body: WorkspacePage(
          children: [
            ?widget.stepper,
            const WorkspacePageHeading(
              title: 'Set up Git Workspace',
              description: 'Check the local tools required to discover repositories and sign in to your providers.',
            ),
            if (_busy)
              Padding(
                padding: EdgeInsets.only(bottom: layout.sm),
                child: const LinearProgressIndicator(),
              ),
            if (_installing case final tool?)
              Padding(
                padding: EdgeInsets.only(bottom: layout.sm),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    tool == SetupTool.credentialStore
                        ? 'Configuring the credential store…'
                        : 'Installing ${tool.label}… Complete any installer prompts.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ),
            if (_status case final status?)
              for (final entry in status.entries)
                _toolCard(entry.key, entry.value, status),
            if (_message case final message?)
              Padding(
                padding: EdgeInsets.only(top: layout.sm),
                child: Semantics(
                  liveRegion: true,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: _messageIsError
                          ? colors.errorContainer
                          : colors.surfaceContainer,
                      borderRadius: BorderRadius.circular(
                        layout.md - layout.xs,
                      ),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: layout.md,
                        vertical: layout.sm,
                      ),
                      child: Row(
                        spacing: layout.sm,
                        children: [
                          Icon(
                            _messageIsError
                                ? Icons.error_outline
                                : Icons.info_outline,
                            color: _messageIsError
                                ? colors.onErrorContainer
                                : colors.onSurfaceVariant,
                            size: layout.iconSize,
                          ),
                          Expanded(
                            child: Text(
                              message,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: _messageIsError
                                    ? colors.onErrorContainer
                                    : colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        bottomNavigationBar: SetupFooter(
          children: [
            if (widget.back != null)
              OutlinedButton(
                onPressed: _busy ? null : widget.back,
                child: const Text('Back'),
              ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                backgroundColor: colors.surfaceContainerLowest,
              ),
              onPressed: _busy ? null : _check,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Recheck'),
            ),
            if (widget.complete != null)
              FilledButton(
                onPressed: _busy || _status == null ? null : _continue,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: layout.sm,
                  children: [
                    Flexible(
                      child: Text(
                        _status?[SetupTool.git] == null
                            ? 'Continue without Git'
                            : widget.back != null
                            ? 'Continue'
                            : 'Continue to workspace',
                      ),
                    ),
                    const Icon(Icons.arrow_forward, size: 16),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _toolCard(SetupTool tool, String? value, SetupStatus status) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final layout = WorkspaceLayout.of(context);
    final detected = value != null;
    final configureGit = tool == SetupTool.git
        ? widget.checkGitExecutable
        : null;
    final actions = [
      if (configureGit != null)
        OutlinedButton(
          onPressed: _busy
              ? null
              : () => showGitExecutableDialog(
                  context,
                  store: widget.store,
                  check: configureGit,
                ),
          child: const Text('Configure'),
        ),
      if (!detected) ...[
        OutlinedButton(
          onPressed: _busy ? null : () => _instructions(tool),
          child: Text(
            tool == SetupTool.credentialStore
                ? 'Instructions'
                : 'Manual install',
          ),
        ),
        if (widget.tools.canInstall(tool))
          FilledButton(
            onPressed:
                _busy ||
                    (tool != SetupTool.git && status[SetupTool.git] == null) ||
                    (tool == SetupTool.credentialStore &&
                        status[SetupTool.manager] == null)
                ? null
                : () => _check(tool),
            child: Text(
              tool == SetupTool.credentialStore ? 'Configure' : 'Install',
            ),
          ),
      ],
    ];
    final details = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: layout.sm,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: detected
                ? colors.secondaryContainer
                : colors.surfaceContainer,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            detected ? Icons.check_circle_outline : Icons.info_outline,
            size: layout.iconSize,
            color: detected ? colors.onSecondaryContainer : colors.primary,
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: layout.sm,
                runSpacing: layout.xs,
                children: [
                  Text(tool.label, style: theme.textTheme.titleSmall),
                  _SetupBadge(
                    label: tool == SetupTool.credentialStore
                        ? (detected ? 'Configured' : 'Not configured')
                        : (detected ? 'Detected' : 'Not detected'),
                    positive: detected,
                  ),
                ],
              ),
              Text(
                tool.description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final controls = Wrap(
      alignment: WrapAlignment.end,
      spacing: layout.xs,
      runSpacing: layout.xs,
      children: actions,
    );
    return Card(
      child: Padding(
        padding: EdgeInsets.all(layout.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: layout.sm,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                if (actions.isEmpty) return details;
                final actionWidth =
                    MediaQuery.textScalerOf(context).scale(14) / 14;
                if (constraints.maxWidth < 560 * actionWidth) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: layout.sm,
                    children: [details, controls],
                  );
                }
                return Row(
                  crossAxisAlignment: tool == SetupTool.git
                      ? CrossAxisAlignment.start
                      : CrossAxisAlignment.center,
                  spacing: layout.md,
                  children: [
                    Expanded(child: details),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * .48,
                      ),
                      child: controls,
                    ),
                  ],
                );
              },
            ),
            if (value != null)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: layout.sm,
                    vertical: layout.xs,
                  ),
                  child: Row(
                    spacing: layout.sm,
                    children: [
                      Expanded(child: Text(value, style: workspaceMono)),
                      if (tool == SetupTool.git)
                        if (_gitPath case final path?)
                          Flexible(
                            child: Tooltip(
                              message: path,
                              child: Text(
                                'Custom path',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          )
                        else
                          Flexible(
                            child: Text(
                              'System PATH',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SetupBadge extends StatelessWidget {
  const _SetupBadge({required this.label, this.positive = false});

  final String label;
  final bool positive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: positive ? colors.secondaryContainer : colors.surfaceContainer,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: positive
                ? colors.onSecondaryContainer
                : colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// Shared top bar for every setup screen.
class SetupAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SetupAppBar({this.showBack = false, super.key});

  final bool showBack;

  @override
  Size get preferredSize => const Size.fromHeight(40);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final layout = WorkspaceLayout.of(context);
    return AppBar(
      toolbarHeight: 40,
      backgroundColor: colors.surfaceContainerLow,
      centerTitle: false,
      automaticallyImplyLeading: showBack,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: layout.sm,
        children: [
          Image.asset(
            'assets/branding/git-workspace.png',
            width: 20,
            height: 20,
            excludeFromSemantics: true,
          ),
          Flexible(
            child: Text(
              'Git Workspace',
              style: theme.textTheme.labelLarge,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const _SetupBadge(label: 'Desktop setup'),
        ],
      ),
      shape: Border(bottom: BorderSide(color: colors.outlineVariant)),
    );
  }
}

/// Bottom action bar shared by every setup screen.
class SetupFooter extends StatelessWidget {
  const SetupFooter({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final layout = WorkspaceLayout.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: layout.pageMaxWidth),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: layout.lg,
                vertical: layout.sm,
              ),
              child: SizedBox(
                width: double.infinity,
                child: OverflowBar(
                  alignment: MainAxisAlignment.spaceBetween,
                  spacing: layout.sm,
                  overflowSpacing: layout.sm,
                  overflowAlignment: OverflowBarAlignment.end,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "1. Welcome · 2. Tools …" progress chips.
class SetupStepper extends StatelessWidget {
  const SetupStepper({required this.labels, required this.current, super.key});

  final List<String> labels;
  final int current;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final layout = WorkspaceLayout.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: layout.md),
      child: Semantics(
        label: 'Step ${current + 1} of ${labels.length}: ${labels[current]}',
        child: ExcludeSemantics(
          child: Wrap(
            spacing: layout.sm,
            runSpacing: layout.xs,
            children: [
              for (final (index, label) in labels.indexed)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: index == current
                        ? colors.primary
                        : colors.surfaceContainer,
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    child: Text(
                      '${index + 1}. $label',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: index == current
                            ? colors.onPrimary
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
