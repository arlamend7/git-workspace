import 'package:material_ui/material_ui.dart';

import '../../shared/themes/workspace_theme.dart';

class CompactSettingsRow extends StatelessWidget {
  const CompactSettingsRow(this.label, {required this.control, super.key});

  static const dropdownWidth = 192.0;

  final String label;
  final Widget control;

  @override
  Widget build(BuildContext context) => Row(
    spacing: WorkspaceLayout.of(context).md,
    children: [
      Expanded(
        child: Text(label, style: Theme.of(context).textTheme.bodySmall),
      ),
      Flexible(
        child: Align(alignment: AlignmentDirectional.centerEnd, child: control),
      ),
    ],
  );
}

class CompactSettingsSwitch extends StatelessWidget {
  const CompactSettingsSwitch(
    this.label, {
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => CompactSettingsRow(
    label,
    control: Semantics(
      label: label,
      child: SizedBox(
        height: WorkspaceLayout.of(context).controlHeight,
        child: Transform.scale(
          scale: .68,
          transformHitTests: false,
          alignment: AlignmentDirectional.centerEnd,
          child: Switch(
            value: value,
            onChanged: onChanged,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            activeTrackColor: Theme.of(context).colorScheme.primary,
            padding: EdgeInsets.zero,
          ),
        ),
      ),
    ),
  );
}
