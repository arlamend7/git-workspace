import 'package:material_ui/material_ui.dart';

import '../themes/workspace_theme.dart';

class WorkspaceDropdown<T> extends StatelessWidget {
  const WorkspaceDropdown({
    required this.value,
    required this.options,
    required this.onChanged,
    this.label,
    this.size,
    super.key,
  });

  final T value;
  final Map<T, String> options;
  final ValueChanged<T?>? onChanged;
  final String? label;
  final WorkspaceControlSize? size;

  @override
  Widget build(BuildContext context) => size == null
      ? _dropdown(context)
      : WorkspaceControlScope(
          size: size!,
          child: Builder(builder: _dropdown),
        );

  Widget _dropdown(BuildContext context) {
    final layout = WorkspaceLayout.of(context);
    final theme = Theme.of(context);
    return DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      style: workspaceType(
        layout.controls.fontSize,
        layout.controls.lineHeight,
        400,
      ),
      iconSize: layout.controls.iconSize,
      borderRadius: BorderRadius.circular(layout.controls.radius),
      dropdownColor: theme.colorScheme.surfaceContainerHigh,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        constraints: BoxConstraints(minHeight: layout.controlHeight),
        contentPadding: EdgeInsets.symmetric(horizontal: layout.inputPadding),
      ),
      selectedItemBuilder: (_) => [
        for (final text in options.values)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
      ],
      items: [
        for (final option in options.entries)
          DropdownMenuItem(
            value: option.key,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: layout.inputPadding),
              child: Text(
                option.value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
      ],
      onChanged: onChanged,
    );
  }
}
