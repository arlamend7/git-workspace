import 'package:material_ui/material_ui.dart';

import '../themes/workspace_theme.dart';

class FolderPickerRow extends StatelessWidget {
  const FolderPickerRow({
    required this.label,
    required this.onPick,
    this.path,
    this.field,
    this.add = false,
    this.showAdd = false,
    this.onAdd,
    super.key,
  });

  final String label;
  final VoidCallback? onPick;
  final String? path;
  final Widget? field;
  final bool add;
  final bool showAdd;
  final VoidCallback? onAdd;

  static const fieldDecoration = InputDecoration(
    isDense: true,
    filled: false,
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: InputBorder.none,
    disabledBorder: InputBorder.none,
  );

  @override
  Widget build(BuildContext context) {
    final layout = WorkspaceLayout.of(context);
    final colors = Theme.of(context).colorScheme;
    Widget frame(Widget child, {Key? key}) => Material(
      key: key,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(layout.controls.radius),
        side: BorderSide(color: colors.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
    return Row(
      spacing: layout.xs,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: frame(
            field ??
                InkWell(
                  onTap: onPick,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: layout.controlHeight,
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: layout.inputPadding,
                      ),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          path ?? label,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(
                                fontFamily: workspaceMono.fontFamily,
                                color: path == null
                                    ? colors.onSurfaceVariant
                                    : colors.onSurface,
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ),
            key: ValueKey('folder-picker-field-$label'),
          ),
        ),
        SizedBox.square(
          dimension: layout.controlHeight,
          child: frame(
            IconButton(
              tooltip: label,
              onPressed: onPick,
              icon: Icon(
                add ? Icons.add : Icons.folder_outlined,
                size: layout.iconSize,
              ),
            ),
          ),
        ),
        if (showAdd)
          SizedBox.square(
            dimension: layout.controlHeight,
            child: frame(
              IconButton(
                tooltip: 'Add folder',
                onPressed: onAdd,
                icon: Icon(Icons.add, size: layout.iconSize),
              ),
            ),
          ),
      ],
    );
  }
}
