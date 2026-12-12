import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/shared/themes/workspace_theme.dart';
import 'package:git_workspace/shared/widgets/workspace_dropdown.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(Color foreground, Color background) {
  final fg = Color.alphaBlend(foreground, background).computeLuminance();
  final bg = background.computeLuminance();
  return (math.max(fg, bg) + .05) / (math.min(fg, bg) + .05);
}

void main() {
  for (final brightness in Brightness.values) {
    test('shared text and control contrast in ${brightness.name} mode', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final theme = workspaceTheme(brightness);
      final colors = theme.colorScheme;
      final input = theme.inputDecorationTheme;
      final surfaces = [
        colors.surface,
        colors.surfaceContainerLowest,
        colors.surfaceContainerLow,
        colors.surfaceContainer,
        colors.surfaceContainerHigh,
        colors.surfaceContainerHighest,
      ];

      void meets(String label, Color foreground, Color background, double min) {
        final ratio = _contrast(foreground, background);
        expect(ratio, greaterThanOrEqualTo(min), reason: '$label: $ratio:1');
      }

      for (final surface in surfaces) {
        for (final (label, color) in [
          ('Primary text', colors.onSurface),
          ('Secondary text', colors.onSurfaceVariant),
          ('Link and incoming changes', colors.primary),
          ('Connected status', colors.secondary),
          ('Local changes', colors.tertiary),
          ('Error', colors.error),
        ]) {
          meets(label, color, surface, 4.5);
        }
        for (final (label, border) in [
          (
            'Enabled input',
            (input.enabledBorder! as OutlineInputBorder).borderSide,
          ),
          (
            'Focused input',
            (input.focusedBorder! as OutlineInputBorder).borderSide,
          ),
          (
            'Outlined button',
            theme.outlinedButtonTheme.style!.side!.resolve({})!,
          ),
          (
            'Selected tab',
            ((theme.tabBarTheme.indicator! as BoxDecoration).border! as Border)
                .top,
          ),
        ]) {
          meets(label, border.color, surface, 3);
        }
      }
      for (final (label, foreground, background) in [
        ('Placeholder', input.hintStyle!.color!, input.fillColor!),
        ('Primary button', colors.onPrimary, colors.primary),
        (
          'Selected repository filter',
          theme.chipTheme.secondaryLabelStyle!.color!,
          theme.chipTheme.selectedColor!,
        ),
        (
          'Default credential',
          colors.onSecondaryContainer,
          colors.secondaryContainer,
        ),
        ('Primary badge', colors.onPrimaryContainer, colors.primaryContainer),
        ('Error notice', colors.onErrorContainer, colors.errorContainer),
      ]) {
        meets(label, foreground, background, 4.5);
      }
    });

    testWidgets('rendered control labels in ${brightness.name} mode', (
      tester,
    ) async {
      final theme = workspaceTheme(brightness);
      final colors = theme.colorScheme;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Column(
              children: [
                const TextField(
                  decoration: InputDecoration(hintText: 'Search'),
                ),
                WorkspaceDropdown<String>(
                  value: 'system',
                  options: const {'system': 'System'},
                  onChanged: (_) {},
                ),
                FilledButton(onPressed: () {}, child: const Text('Save')),
                ChoiceChip(
                  label: const Text('Selected'),
                  selected: true,
                  onSelected: (_) {},
                ),
              ],
            ),
          ),
        ),
      );
      for (final (label, background) in [
        ('Search', theme.inputDecorationTheme.fillColor!),
        ('System', theme.inputDecorationTheme.fillColor!),
        ('Save', colors.primary),
        ('Selected', theme.chipTheme.selectedColor!),
      ]) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(label),
        );
        final color = paragraph.text.style?.color;
        expect(color, isNotNull, reason: label);
        expect(
          _contrast(color!, background),
          greaterThanOrEqualTo(4.5),
          reason: label,
        );
      }
    });
  }
}
