import 'package:flutter_test/flutter_test.dart';
import 'package:git_workspace/shared/themes/workspace_theme.dart';
import 'package:git_workspace/shared/widgets/workspace_dropdown.dart';
import 'package:material_ui/material_ui.dart';

import 'field_alignment.dart';

void main() {
  test('control contexts map to exactly three sizes', () {
    expect(WorkspaceControlSize.values.map((size) => size.name), [
      'standard',
      'compact',
      'small',
    ]);
    expect(WorkspaceControlContext.form.size, WorkspaceControlSize.standard);
    expect(
      WorkspaceControlContext.cardHeader.size,
      WorkspaceControlSize.compact,
    );
    expect(WorkspaceControlContext.denseTable.size, WorkspaceControlSize.small);
  });

  for (final brightness in Brightness.values) {
    testWidgets('controls share contextual dimensions in ${brightness.name}', (
      tester,
    ) async {
      Widget controls(String id) => Builder(
        builder: (context) {
          final size = WorkspaceControlSize.of(context);
          return Row(
            children: [
              Expanded(
                child: TextField(
                  key: ValueKey('$id-input'),
                  decoration: const InputDecoration(hintText: 'Placeholder'),
                ),
              ),
              SizedBox(
                width: 100,
                child: WorkspaceDropdown<String>(
                  key: ValueKey('$id-dropdown'),
                  value: 'a',
                  label: id == 'nestedForm' ? 'Field label' : null,
                  options: const {'a': 'Option'},
                  onChanged: (_) {},
                ),
              ),
              FilledButton(
                key: ValueKey('$id-button'),
                onPressed: () {},
                child: const Text('Save'),
              ),
              IconButton(
                key: ValueKey('$id-icon'),
                onPressed: () {},
                tooltip: 'Open',
                icon: const Icon(Icons.folder_open),
              ),
              Text('${size.height}'),
            ],
          );
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: workspaceTheme(brightness),
          home: Scaffold(
            body: Column(
              children: [
                controls('standard'),
                WorkspaceControlScope.region(
                  region: WorkspaceControlContext.cardContent,
                  child: Column(
                    children: [
                      controls('compact'),
                      WorkspaceControlScope.region(
                        region: WorkspaceControlContext.form,
                        child: controls('nestedForm'),
                      ),
                      WorkspaceControlScope.region(
                        region: WorkspaceControlContext.form,
                        override: WorkspaceControlSize.small,
                        child: controls('small'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      for (final (id, height) in [
        ('standard', 36.0),
        ('compact', 32.0),
        ('small', 28.0),
        ('nestedForm', 36.0),
      ]) {
        for (final type in ['input', 'dropdown', 'button', 'icon']) {
          final size = tester.getSize(find.byKey(ValueKey('$id-$type')));
          expect(size.height, height, reason: '$id $type');
          if (type == 'icon') expect(size.width, height);
        }
      }
      for (final id in ['standard', 'compact', 'small', 'nestedForm']) {
        final input = find.byKey(ValueKey('$id-input'));
        final bounds = tester.getRect(input);
        final baseline = expectCenteredHint(tester, input, 'Placeholder');
        await tester.enterText(input, 'Entered');
        await tester.pumpAndSettle();
        expectCenteredValue(tester, input, baseline);
        expect(tester.getRect(input), bounds);
        final dropdown = find.byKey(ValueKey('$id-dropdown'));
        final selected = find.descendant(
          of: dropdown,
          matching: find.text('Option'),
        );
        expect(
          tester.getCenter(selected).dy,
          closeTo(tester.getCenter(dropdown).dy, 1),
        );
      }
      final iconButton = find.byKey(const ValueKey('standard-icon'));
      final glyph = find.descendant(
        of: iconButton,
        matching: find.byIcon(Icons.folder_open),
      );
      expect(tester.getCenter(glyph), tester.getCenter(iconButton));
      final button = find.byKey(const ValueKey('standard-button'));
      final buttonLabel = find.descendant(
        of: button,
        matching: find.text('Save'),
      );
      expect(tester.getCenter(buttonLabel), tester.getCenter(button));
    });
  }
  testWidgets('floating labels and secure values share the field center', (
    tester,
  ) async {
    const fieldKey = ValueKey('secure-field');
    await tester.pumpWidget(
      MaterialApp(
        theme: workspaceTheme(Brightness.light),
        home: Scaffold(
          body: TextFormField(
            key: fieldKey,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Access token'),
          ),
        ),
      ),
    );
    final field = find.byKey(fieldKey);
    final baseline = expectCenteredHint(tester, field, 'Access token');
    await tester.enterText(field, 'example-token');
    await tester.pumpAndSettle();
    expectCenteredValue(tester, field, baseline);
  });

  testWidgets('validation stays outside the outlined boundary', (tester) async {
    final key = GlobalKey<FormFieldState<String>>();
    await tester.pumpWidget(
      MaterialApp(
        theme: workspaceTheme(Brightness.light),
        home: Scaffold(
          body: TextFormField(
            key: key,
            validator: (_) => 'Required',
            decoration: const InputDecoration(hintText: 'Name'),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byKey(key)).height, 36);
    key.currentState!.validate();
    await tester.pumpAndSettle();
    final error = tester.getRect(find.text('Required'));
    expect(
      error.top,
      greaterThanOrEqualTo(tester.getTopLeft(find.byKey(key)).dy + 36),
    );
    expect(tester.getCenter(find.text('Name')).dy, closeTo(18, 1));
  });

  testWidgets('large accessibility text can increase control height', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: workspaceTheme(Brightness.dark),
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(3)),
          child: Scaffold(
            body: Column(
              children: [
                const TextField(decoration: InputDecoration(hintText: 'Name')),
                FilledButton(onPressed: () {}, child: const Text('Save')),
                WorkspaceDropdown<String>(
                  value: 'a',
                  options: const {'a': 'Option'},
                  onChanged: (_) {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    for (final type in [
      TextField,
      FilledButton,
      DropdownButtonFormField<String>,
    ]) {
      expect(tester.getSize(find.byType(type)).height, greaterThan(36));
    }
  });
  testWidgets('busy and disabled buttons keep the same bounds', (tester) async {
    Widget view({required bool busy}) => MaterialApp(
      theme: workspaceTheme(Brightness.light),
      home: Scaffold(
        body: FilledButton(
          onPressed: busy ? null : () {},
          child: WorkspaceBusyLabel(
            'Check for updates',
            'Checking…',
            busy: busy,
          ),
        ),
      ),
    );
    await tester.pumpWidget(view(busy: false));
    final button = find.byType(FilledButton);
    final bounds = tester.getRect(button);
    await tester.pumpWidget(view(busy: true));
    await tester.pumpAndSettle();
    expect(tester.getRect(button), bounds);
  });
}
