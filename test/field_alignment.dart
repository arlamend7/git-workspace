import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Finder editableIn(Finder field) =>
    find.descendant(of: field, matching: find.byType(EditableText));

double expectCenteredHint(WidgetTester tester, Finder field, String hint) {
  final text = find.descendant(of: field, matching: find.text(hint));
  expect(tester.getCenter(text).dy, closeTo(tester.getCenter(field).dy, 1));
  final paragraph = tester.renderObject<RenderParagraph>(text);
  return paragraph
          .localToGlobal(
            Offset(
              0,
              paragraph.computeDistanceToActualBaseline(
                TextBaseline.alphabetic,
              ),
            ),
          )
          .dy -
      tester.getTopLeft(field).dy;
}

void expectCenteredValue(WidgetTester tester, Finder field, double baseline) {
  final editable = editableIn(field);
  expect(tester.getCenter(editable).dy, closeTo(tester.getCenter(field).dy, 1));
  final render = tester.state<EditableTextState>(editable).renderEditable;
  final valueBaseline =
      render
          .localToGlobal(
            Offset(
              0,
              render.computeDistanceToActualBaseline(TextBaseline.alphabetic),
            ),
          )
          .dy -
      tester.getTopLeft(field).dy;
  expect(valueBaseline, closeTo(baseline, 1));
}
