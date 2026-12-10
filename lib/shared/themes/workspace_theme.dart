import 'package:material_ui/material_ui.dart';

ThemeData workspaceTheme(Brightness brightness) => ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: const Color(0xfff19148),
    brightness: brightness,
  ),
);
