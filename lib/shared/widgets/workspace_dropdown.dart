import 'package:material_ui/material_ui.dart';

import '../themes/workspace_theme.dart';

class WorkspaceDropdown<T> extends StatelessWidget {
  const WorkspaceDropdown({
    required this.value,
    required this.options,
    required this.onChanged,
    this.label,
    this.hint,
    this.size,
    this.disabledOptions = const {},
    super.key,
  });

  final T? value;
  final Map<T, String> options;
  final ValueChanged<T?>? onChanged;
  final String? label;
  final String? hint;
  final WorkspaceControlSize? size;
  final Set<T> disabledOptions;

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
      hint: hint == null
          ? null
          : Text(hint!, maxLines: 1, overflow: TextOverflow.ellipsis),
      isExpanded: true,
      style: workspaceType(
        layout.controls.fontSize,
        layout.controls.lineHeight,
        400,
      ).copyWith(color: theme.colorScheme.onSurface),
      iconSize: layout.controls.iconSize,
      borderRadius: BorderRadius.circular(layout.controls.radius),
      dropdownColor: theme.colorScheme.surfaceContainerHigh,
      icon: SizedBox(
        height: layout.controlHeight,
        child: const Icon(Icons.arrow_drop_down),
      ),
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        contentPadding: EdgeInsets.symmetric(
          horizontal: layout.inputPadding,
          // Center Material's 24 px dense dropdown row inside the border.
          vertical: (layout.controlHeight - 24) / 2,
        ),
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
            enabled: !disabledOptions.contains(option.key),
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
