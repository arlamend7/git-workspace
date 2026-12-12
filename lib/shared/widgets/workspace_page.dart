import 'package:material_ui/material_ui.dart';

import '../themes/workspace_theme.dart';

class WorkspacePage extends StatelessWidget {
  const WorkspacePage({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final layout = WorkspaceLayout.of(context);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: layout.pageMaxWidth),
        child: ListView(padding: layout.pagePadding, children: children),
      ),
    );
  }
}

class WorkspacePageHeading extends StatelessWidget {
  const WorkspacePageHeading({
    required this.title,
    required this.description,
    this.actions = const [],
    super.key,
  });

  final String title;
  final String description;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final layout = WorkspaceLayout.of(context);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: layout.xs,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: theme.textTheme.headlineSmall),
        ),
        Text(
          description,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    final controls = Wrap(
      spacing: layout.xs,
      runSpacing: layout.xs,
      children: actions,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: layout.md),
      child: actions.isEmpty
          ? heading
          : LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < layout.formWidth) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: layout.sm,
                    children: [heading, controls],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: layout.sm,
                  children: [
                    Expanded(child: heading),
                    Flexible(
                      flex: 2,
                      child: Align(
                        alignment: AlignmentDirectional.topEnd,
                        child: controls,
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}

class WorkspaceItemIcon extends StatelessWidget {
  const WorkspaceItemIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final layout = WorkspaceLayout.of(context);
    return Container(
      width: layout.iconFrameSize,
      height: layout.iconFrameSize,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(layout.sm),
      ),
      child: Icon(icon, color: colors.primary, size: layout.iconSize),
    );
  }
}
