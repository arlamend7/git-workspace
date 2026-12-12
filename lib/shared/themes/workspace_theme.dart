import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

ThemeData workspaceTheme(Brightness brightness, {bool compactLists = false}) {
  final dark = brightness == Brightness.dark;
  final colors =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff1d4ed8),
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xffb7c4ff) : const Color(0xff0037b0),
        onPrimary: dark ? const Color(0xff002682) : const Color(0xffffffff),
        primaryContainer: dark
            ? const Color(0xff28386f)
            : const Color(0xffdce3ff),
        onPrimaryContainer: dark
            ? const Color(0xffcad3ff)
            : const Color(0xff002682),
        secondary: dark ? const Color(0xff6bd8cb) : const Color(0xff006a61),
        onSecondary: dark ? const Color(0xff003732) : const Color(0xffffffff),
        secondaryContainer: dark
            ? const Color(0xff174d47)
            : const Color(0xff86f2e4),
        onSecondaryContainer: dark
            ? const Color(0xffa1f5e9)
            : const Color(0xff00534b),
        tertiary: dark ? const Color(0xffffb59c) : const Color(0xff7f2500),
        surface: dark ? const Color(0xff11131b) : const Color(0xfffaf8ff),
        surfaceContainerLowest: dark
            ? const Color(0xff0c0e16)
            : const Color(0xffffffff),
        surfaceContainerLow: dark
            ? const Color(0xff1a1b23)
            : const Color(0xfff3f2fe),
        surfaceContainer: dark
            ? const Color(0xff1e1f27)
            : const Color(0xffededf9),
        surfaceContainerHigh: dark
            ? const Color(0xff282932)
            : const Color(0xffe8e7f3),
        surfaceContainerHighest: dark
            ? const Color(0xff33343d)
            : const Color(0xffe2e1ed),
        onSurface: dark ? const Color(0xffe2e1ed) : const Color(0xff1a1b23),
        onSurfaceVariant: dark
            ? const Color(0xffc4c5d7)
            : const Color(0xff434655),
        outline: dark ? const Color(0xff8e90a0) : const Color(0xff747686),
        outlineVariant: dark
            ? const Color(0xff434655)
            : const Color(0xffc4c5d7),
        error: dark ? const Color(0xffffb4ab) : const Color(0xffba1a1a),
      );
  final layout = WorkspaceLayout(compactLists: compactLists);
  final platform = defaultTargetPlatform;
  final segmentedTabs = platform == TargetPlatform.macOS;
  final base = ThemeData(colorScheme: colors, fontFamily: 'Geist');
  final defaults = base.textTheme.apply(
    bodyColor: colors.onSurface,
    displayColor: colors.onSurface,
  );
  final text = defaults
      .copyWith(
        headlineSmall: workspaceType(
          18,
          26,
          600,
          heading: true,
          tracking: -.15,
        ),
        titleLarge: workspaceType(18, 26, 600, heading: true, tracking: -.15),
        titleMedium: workspaceType(16, 24, 600),
        titleSmall: workspaceType(14, 20, 500),
        bodyLarge: workspaceType(15, 22, 400),
        bodyMedium: workspaceType(14, 20, 400),
        bodySmall: workspaceType(12, 18, 400),
        labelLarge: workspaceType(14, 20, 500),
        labelMedium: workspaceType(12, 16, 500, tracking: .25),
        labelSmall: workspaceType(11, 14, 500, tracking: .3),
      )
      .apply(bodyColor: colors.onSurface, displayColor: colors.onSurface);
  final outline = BorderSide(color: colors.outlineVariant);
  final panel = layout.panelShape(outline);
  final cardColor = dark
      ? colors.surfaceContainerLow
      : colors.surfaceContainerLowest;
  return _controlTheme(
    base.copyWith(
      extensions: [layout],
      textTheme: text,
      scaffoldBackgroundColor: colors.surface,
      appBarTheme: AppBarThemeData(
        backgroundColor: cardColor,
        foregroundColor: colors.onSurface,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: layout.toolbarHeight,
        titleSpacing: layout.lg,
        titleTextStyle: text.titleMedium,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: colors.primary,
        unselectedLabelColor: colors.onSurfaceVariant,
        labelStyle: segmentedTabs ? text.labelMedium : text.labelLarge,
        indicatorColor: colors.primary,
        dividerColor: colors.outlineVariant,
        indicator: segmentedTabs
            ? BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(layout.sm),
                border: Border.all(color: colors.primary),
              )
            : null,
        indicatorSize: segmentedTabs
            ? TabBarIndicatorSize.tab
            : TabBarIndicatorSize.label,
        tabAlignment: segmentedTabs ? TabAlignment.fill : TabAlignment.start,
        labelPadding: EdgeInsets.symmetric(horizontal: layout.md),
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: 0,
        margin: EdgeInsets.only(bottom: layout.sm),
        shape: panel,
        clipBehavior: Clip.antiAlias,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(
          horizontal: layout.md,
          vertical: layout.xs,
        ),
        minLeadingWidth: layout.iconFrameSize,
        horizontalTitleGap: layout.sm,
        iconColor: colors.primary,
        titleTextStyle: text.titleSmall,
        subtitleTextStyle: text.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        collapsedShape: const Border(),
        shape: Border(bottom: outline),
        iconColor: colors.primary,
        collapsedIconColor: colors.onSurfaceVariant,
      ),
      dividerTheme: DividerThemeData(
        color: colors.outlineVariant,
        thickness: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        shape: panel,
        insetPadding: EdgeInsets.all(layout.lg),
        titleTextStyle: text.titleLarge,
        actionsPadding: EdgeInsets.fromLTRB(layout.lg, 0, layout.lg, layout.md),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: colors.surfaceContainerLow,
        selectedColor: colors.primary,
        labelStyle: text.labelMedium,
        secondaryLabelStyle: text.labelMedium?.copyWith(
          color: colors.onPrimary,
        ),
        showCheckmark: false,
        shape: const StadiumBorder(),
        side: BorderSide.none,
      ),
    ),
    WorkspaceControlSize.standard,
  );
}

enum WorkspaceControlSize {
  standard(36, 14, 20, 18, 12, 8, 8),
  compact(32, 13, 18, 16, 10, 6, 6),
  small(28, 12, 16, 14, 8, 4, 6);

  const WorkspaceControlSize(
    this.height,
    this.fontSize,
    this.lineHeight,
    this.iconSize,
    this.horizontalPadding,
    this.gap,
    this.radius,
  );

  final double height,
      fontSize,
      lineHeight,
      iconSize,
      horizontalPadding,
      gap,
      radius;

  static WorkspaceControlSize of(
    BuildContext context, {
    WorkspaceControlSize? override,
  }) => override ?? WorkspaceLayout.of(context).controls;
}

enum WorkspaceControlContext {
  page,
  pageHeader,
  form,
  dialog,
  dialogFooter,
  settings,
  cardContent,
  cardHeader,
  toolbar,
  listActions,
  overflowMenu,
  denseTable,
  inlineAction;

  WorkspaceControlSize get size => switch (this) {
    cardContent ||
    cardHeader ||
    toolbar ||
    listActions ||
    overflowMenu => WorkspaceControlSize.compact,
    denseTable || inlineAction => WorkspaceControlSize.small,
    _ => WorkspaceControlSize.standard,
  };
}

/// Applies control sizing to an explicitly chosen functional region.
class WorkspaceControlScope extends StatelessWidget {
  const WorkspaceControlScope({
    required WorkspaceControlSize size,
    required this.child,
    super.key,
  }) : sizeOverride = size,
       region = null;

  const WorkspaceControlScope.region({
    required this.region,
    WorkspaceControlSize? override,
    required this.child,
    super.key,
  }) : sizeOverride = override;

  final WorkspaceControlContext? region;
  final WorkspaceControlSize? sizeOverride;
  WorkspaceControlSize get size =>
      sizeOverride ?? region?.size ?? WorkspaceControlSize.standard;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Theme(data: _controlTheme(Theme.of(context), size), child: child);
}

/// Centers a button's icon and label together using the control's spacing.
class WorkspaceButtonLabel extends StatelessWidget {
  const WorkspaceButtonLabel({
    required this.icon,
    required this.label,
    super.key,
  });

  final Widget icon;
  final Widget label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: WorkspaceControlSize.of(context).gap,
    children: [
      icon,
      Flexible(child: label),
    ],
  );
}

/// Reserves the space required by both labels during an asynchronous action.
class WorkspaceBusyLabel extends StatelessWidget {
  const WorkspaceBusyLabel(
    this.label,
    this.busyLabel, {
    required this.busy,
    super.key,
  });

  final String label;
  final String busyLabel;
  final bool busy;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      _label(label, visible: !busy),
      _label(busyLabel, visible: busy),
    ],
  );

  Widget _label(String text, {required bool visible}) => Visibility(
    visible: visible,
    maintainState: true,
    maintainAnimation: true,
    maintainSize: true,
    child: Text(text),
  );
}

ThemeData _controlTheme(ThemeData base, WorkspaceControlSize size) {
  final colors = base.colorScheme;
  final layout = base.extension<WorkspaceLayout>() ?? const WorkspaceLayout();
  final outline = BorderSide(color: colors.outline);
  final controlRadius = BorderRadius.circular(size.radius);
  final control = RoundedRectangleBorder(borderRadius: controlRadius);
  final inputBorder = OutlineInputBorder(
    borderRadius: controlRadius,
    borderSide: outline,
  );
  final inputText = workspaceType(size.fontSize, size.lineHeight, 400);
  final buttonText = workspaceType(size.fontSize, size.lineHeight, 500);
  final buttonPadding = EdgeInsets.symmetric(
    horizontal: size.horizontalPadding,
  );
  final buttonSize = Size(0, size.height);
  return base.copyWith(
    extensions: [
      ...base.extensions.values.where(
        (extension) => extension is! WorkspaceLayout,
      ),
      WorkspaceLayout(compactLists: layout.compactLists, controls: size),
    ],
    textTheme: base.textTheme.copyWith(bodyLarge: inputText),
    menuButtonTheme: MenuButtonThemeData(
      style: MenuItemButton.styleFrom(
        minimumSize: buttonSize,
        padding: buttonPadding,
        iconSize: size.iconSize,
        textStyle: buttonText,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        shape: control,
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      hintStyle: inputText.copyWith(color: colors.onSurfaceVariant),
      filled: true,
      fillColor: colors.surfaceContainerLowest,
      isDense: true,
      constraints: BoxConstraints(minHeight: size.height),
      prefixIconConstraints: BoxConstraints.tightFor(
        width: size.height,
        height: size.height,
      ),
      suffixIconConstraints: BoxConstraints.tightFor(
        width: size.height,
        height: size.height,
      ),
      contentPadding: EdgeInsets.symmetric(
        horizontal: size.horizontalPadding,
        vertical: (size.height - size.lineHeight) / 2,
      ),
      border: inputBorder,
      enabledBorder: inputBorder,
      disabledBorder: inputBorder.copyWith(
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      focusedBorder: inputBorder.copyWith(
        borderSide: BorderSide(color: colors.primary, width: 2),
      ),
      errorBorder: inputBorder.copyWith(
        borderSide: BorderSide(color: colors.error),
      ),
      focusedErrorBorder: inputBorder.copyWith(
        borderSide: BorderSide(color: colors.error, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: buttonPadding,
        minimumSize: buttonSize,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        textStyle: buttonText,
        iconSize: size.iconSize,
        shape: control,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        padding: buttonPadding,
        minimumSize: buttonSize,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        textStyle: buttonText,
        iconSize: size.iconSize,
        shape: control,
        side: outline,
        foregroundColor: colors.onSurface,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        padding: buttonPadding,
        minimumSize: buttonSize,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        textStyle: buttonText,
        iconSize: size.iconSize,
        shape: control,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        shape: control,
        iconSize: size.iconSize,
        minimumSize: Size.square(size.height),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
      ),
    ),
  );
}

/// Layout dimensions for desktop surfaces without a corresponding Material theme.
class WorkspaceLayout extends ThemeExtension<WorkspaceLayout> {
  const WorkspaceLayout({
    this.compactLists = false,
    this.controls = WorkspaceControlSize.standard,
  });

  final WorkspaceControlSize controls;

  final bool compactLists;

  static WorkspaceLayout of(BuildContext context) =>
      Theme.of(context).extension<WorkspaceLayout>() ?? const WorkspaceLayout();

  double get xs => 4;
  double get sm => 8;
  double get md => 16;
  double get lg => 24;
  double get pageMaxWidth => 1120;
  double get formWidth => 520;
  double get branchListHeight => 250;
  double get iconSize => controls.iconSize;
  double get iconFrameSize => 36;
  double get controlHeight => controls.height;
  double get inputPadding => controls.horizontalPadding;
  double get listRowPadding => compactLists ? sm : md;
  double get toolbarHeight => 44;
  double get segmentedTabHeight => 28;
  double get segmentedBarWidth => 384;

  RoundedRectangleBorder panelShape(BorderSide side) => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
    side: side,
  );

  EdgeInsets get pagePadding => EdgeInsets.all(lg);
  EdgeInsets get emptyPadding => EdgeInsets.symmetric(vertical: lg);

  @override
  WorkspaceLayout copyWith() => this;

  @override
  WorkspaceLayout lerp(WorkspaceLayout? other, double t) =>
      t < .5 ? this : other ?? this;
}

/// Gives Material's painted input container the control's minimum height.
InputDecoration workspaceMinimumInputHeight(
  BuildContext context,
  InputDecoration decoration,
) {
  final size = WorkspaceControlSize.of(context);
  return decoration.copyWith(
    suffixIcon: const SizedBox.shrink(),
    suffixIconConstraints: BoxConstraints(
      minHeight: size.height,
      minWidth: size.horizontalPadding,
    ),
  );
}

TextStyle workspaceType(
  double size,
  double lineHeight,
  double weight, {
  bool heading = false,
  double tracking = 0,
}) => TextStyle(
  fontFamily: heading ? 'Space Grotesk' : 'Geist',
  fontSize: size,
  height: lineHeight / size,
  letterSpacing: tracking,
  fontVariations: [FontVariation.weight(weight)],
);

const workspaceMono = TextStyle(
  fontFamily: 'Space Mono',
  fontSize: 12,
  height: 16 / 12,
);
