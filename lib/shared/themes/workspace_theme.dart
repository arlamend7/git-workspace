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
  final controlRadius = BorderRadius.circular(8);
  final control = RoundedRectangleBorder(borderRadius: controlRadius);
  final outline = BorderSide(color: colors.outlineVariant);
  final panel = layout.panelShape(outline);
  final cardColor = dark
      ? colors.surfaceContainerLow
      : colors.surfaceContainerLowest;
  final inputBorder = OutlineInputBorder(
    borderRadius: controlRadius,
    borderSide: outline,
  );
  final buttonPadding = EdgeInsets.symmetric(
    horizontal: layout.md,
    vertical: (layout.controlHeight - layout.iconSize) / 2,
  );
  final buttonSize = Size(0, layout.controlHeight);
  return base.copyWith(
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
          ? BoxDecoration(color: cardColor, borderRadius: controlRadius)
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
    dividerTheme: DividerThemeData(color: colors.outlineVariant, thickness: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: cardColor,
      surfaceTintColor: Colors.transparent,
      shape: panel,
      insetPadding: EdgeInsets.all(layout.lg),
      titleTextStyle: text.titleLarge,
      actionsPadding: EdgeInsets.fromLTRB(layout.lg, 0, layout.lg, layout.md),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: colors.surfaceContainerLowest,
      isDense: true,
      constraints: BoxConstraints(minHeight: layout.inputHeight),
      prefixIconConstraints: BoxConstraints.tightFor(
        width: layout.controlHeight,
        height: layout.controlHeight,
      ),
      suffixIconConstraints: BoxConstraints.tightFor(
        width: layout.controlHeight,
        height: layout.controlHeight,
      ),
      contentPadding: EdgeInsets.symmetric(
        horizontal: layout.inputPadding,
        vertical: 12,
      ),
      border: inputBorder,
      enabledBorder: inputBorder,
      disabledBorder: inputBorder,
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
        textStyle: text.labelMedium,
        iconSize: layout.iconSize,
        shape: control,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        padding: buttonPadding,
        minimumSize: buttonSize,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        textStyle: text.labelMedium,
        iconSize: layout.iconSize,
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
        textStyle: text.labelMedium,
        iconSize: layout.iconSize,
        shape: control,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        shape: control,
        iconSize: layout.iconSize,
        minimumSize: Size.square(layout.controlHeight),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: colors.surfaceContainerLow,
      selectedColor: colors.primary,
      labelStyle: text.labelMedium,
      secondaryLabelStyle: text.labelMedium?.copyWith(color: colors.onPrimary),
      showCheckmark: false,
      shape: const StadiumBorder(),
      side: outline,
    ),
  );
}

/// Layout dimensions for desktop surfaces without a corresponding Material theme.
class WorkspaceLayout extends ThemeExtension<WorkspaceLayout> {
  const WorkspaceLayout({this.compactLists = false});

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
  double get iconSize => 18;
  double get iconFrameSize => 36;
  double get controlHeight => 36;
  double get inputHeight => 48;
  double get inputPadding => 12;
  double get listRowPadding => compactLists ? sm : md;
  double get toolbarHeight => 44;
  double get segmentedTabHeight => 36;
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
