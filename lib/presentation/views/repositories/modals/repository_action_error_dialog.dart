import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domains/repositories/models/git_failure.dart';
import '../../../../shared/themes/workspace_theme.dart';

class RepositoryActionErrorDialog extends StatefulWidget {
  const RepositoryActionErrorDialog({
    required this.title,
    required this.repositoryContext,
    required this.failures,
    this.onOpenTerminal,
    super.key,
  });

  final String title;
  final String repositoryContext;
  final List<GitFailure> failures;
  final VoidCallback? onOpenTerminal;

  @override
  State<RepositoryActionErrorDialog> createState() =>
      _RepositoryActionErrorDialogState();
}

class _RepositoryActionErrorDialogState
    extends State<RepositoryActionErrorDialog> {
  String _copyLabel = 'Copy error';

  String _output(GitFailure failure) => [
    if (failure.output case final output? when output.isNotEmpty)
      output
    else
      failure.message,
    if (failure.exitCode case final code?) 'exit code $code',
  ].join('\n');

  String _diagnostic(GitFailure failure) => [
    if (failure.command case final command?) '\$ $command',
    _output(failure),
  ].join('\n');

  Future<void> _copy() async {
    try {
      await Clipboard.setData(
        ClipboardData(text: widget.failures.map(_diagnostic).join('\n\n')),
      );
      if (mounted) setState(() => _copyLabel = 'Copied');
    } catch (_) {
      if (mounted) setState(() => _copyLabel = 'Could not copy');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final layout = WorkspaceLayout.of(context);

    return AlertDialog(
      semanticLabel: widget.title,
      scrollable: true,
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: layout.sm,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.errorContainer,
              borderRadius: BorderRadius.circular(layout.sm),
            ),
            child: Padding(
              padding: EdgeInsets.all(layout.sm),
              child: Icon(Icons.error_outline, color: colors.error, size: 18),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: layout.xs,
              children: [
                Text(widget.title),
                Row(
                  spacing: layout.xs,
                  children: [
                    Icon(
                      Icons.folder_outlined,
                      size: 14,
                      color: colors.onSurfaceVariant,
                    ),
                    Expanded(
                      child: Text(
                        widget.repositoryContext,
                        style: workspaceMono.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Close dialog',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      content: SizedBox(
        width: 540,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: layout.sm,
          children: [
            OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              spacing: layout.sm,
              children: [
                Text('Error details', style: theme.textTheme.labelMedium),
                OutlinedButton.icon(
                  onPressed: _copy,
                  icon: const Icon(Icons.content_copy, size: 14),
                  label: Text(_copyLabel),
                ),
              ],
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                border: Border.all(color: colors.outlineVariant),
                borderRadius: BorderRadius.circular(layout.sm),
              ),
              child: Padding(
                padding: EdgeInsets.all(layout.sm),
                child: SelectableText.rich(
                  TextSpan(
                    style: workspaceMono,
                    children: [
                      for (
                        var index = 0;
                        index < widget.failures.length;
                        index++
                      ) ...[
                        if (index > 0) const TextSpan(text: '\n\n'),
                        if (widget.failures[index].command case final command?)
                          TextSpan(
                            text: '\$ $command\n',
                            style: TextStyle(color: colors.onSurfaceVariant),
                          ),
                        TextSpan(
                          text: _output(widget.failures[index]),
                          style: TextStyle(color: colors.error),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Divider(),
            OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              spacing: layout.sm,
              overflowSpacing: layout.sm,
              overflowAlignment: OverflowBarAlignment.end,
              children: [
                if (widget.onOpenTerminal case final openTerminal?)
                  TextButton.icon(
                    onPressed: openTerminal,
                    icon: const Icon(Icons.terminal, size: 16),
                    label: const Text('Open terminal'),
                  )
                else
                  const SizedBox.shrink(),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: layout.sm,
                  runSpacing: layout.sm,
                  children: [
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Dismiss'),
                    ),
                    FilledButton.icon(
                      onPressed: () => Navigator.of(context).pop(true),
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
