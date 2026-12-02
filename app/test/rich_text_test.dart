import 'package:dona_galleta/core/rich_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

TextEditingValue _selected(String text, int start, int end) => TextEditingValue(
  text: text,
  selection: TextSelection(baseOffset: start, extentOffset: end),
);

void main() {
  group('parseRichText', () {
    test('bold, italic and underline runs', () {
      expect(parseRichText('Hola **mundo** y *tú* con __raya__'), [
        const RichRun('Hola '),
        const RichRun('mundo', bold: true),
        const RichRun(' y '),
        const RichRun('tú', italic: true),
        const RichRun(' con '),
        const RichRun('raya', underline: true),
      ]);
    });

    test('styles combine', () {
      expect(parseRichText('***todo***'), [
        const RichRun('todo', bold: true, italic: true),
      ]);
    });

    test('plain text descriptions are unchanged', () {
      for (final text in [
        'Lapiceros de madera.\n\nPerfectos para cumpleaños.',
        'Precio por unidad*',
        'snake_case y 5 * 3 = 15',
        'Tamaño 2*3 cm, <b>no</b> es HTML',
        '',
      ]) {
        expect(richPlainText(text), text);
      }
      expect(parseRichText('5 * 3'), [const RichRun('5 * 3')]);
    });

    test('an unpaired marker is text', () {
      expect(parseRichText('**a** y **b'), [
        const RichRun('a', bold: true),
        const RichRun(' y **b'),
      ]);
    });

    test('backslash escapes markers', () {
      expect(richPlainText(r'\*\*no\*\* y \_\_tampoco\_\_ \\'),
          r'**no** y __tampoco__ \');
      expect(richPlainText(r'C:\carpeta'), r'C:\carpeta');
    });
  });

  group('toggleRichFormat', () {
    test('wraps the selection and keeps it selected', () {
      final v = toggleRichFormat(_selected('hola mundo', 5, 10), RichFormat.bold);
      expect(v.text, 'hola **mundo**');
      expect(v.selection, const TextSelection(baseOffset: 7, extentOffset: 12));
    });

    test('toggling again removes the markers', () {
      final on = toggleRichFormat(_selected('hola mundo', 5, 10), RichFormat.underline);
      expect(on.text, 'hola __mundo__');
      final off = toggleRichFormat(on, RichFormat.underline);
      expect(off.text, 'hola mundo');
      expect(off.selection, const TextSelection(baseOffset: 5, extentOffset: 10));
    });

    test('a selection that includes its markers is unwrapped', () {
      expect(toggleRichFormat(_selected('a **b** c', 2, 7), RichFormat.bold).text,
          'a b c');
    });

    test('italic and bold stack and come off separately', () {
      final bold = toggleRichFormat(_selected('x', 0, 1), RichFormat.bold);
      final both = toggleRichFormat(bold, RichFormat.italic);
      expect(both.text, '***x***');
      expect(toggleRichFormat(both, RichFormat.bold).text, '*x*');
      expect(toggleRichFormat(both, RichFormat.italic).text, '**x**');
      // Italic on bold text adds a star, it doesn't take one from the bold.
      expect(toggleRichFormat(bold, RichFormat.italic).text, '***x***');
    });

    test('with nothing selected inserts an empty pair', () {
      final v = toggleRichFormat(
        const TextEditingValue(
          text: 'ab',
          selection: TextSelection.collapsed(offset: 1),
        ),
        RichFormat.italic,
      );
      expect(v.text, 'a**b');
      expect(v.selection, const TextSelection.collapsed(offset: 2));
    });
  });

  testWidgets('RichDescription shows the text without marks, styled', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: RichDescription('Hola **mundo** y *tú*')),
      ),
    );
    expect(find.text('Hola mundo y tú'), findsOneWidget);
    expect(find.textContaining('**'), findsNothing);
    final text = tester.widget<RichText>(find.byType(RichText).first);
    final spans = <TextSpan>[];
    text.text.visitChildren((span) {
      if (span is TextSpan && span.text != null) spans.add(span);
      return true;
    });
    expect(
      spans.firstWhere((s) => s.text == 'mundo').style?.fontWeight,
      FontWeight.bold,
    );
    expect(
      spans.firstWhere((s) => s.text == 'tú').style?.fontStyle,
      FontStyle.italic,
    );
  });

  testWidgets('RichTextField: B button and Ctrl+U format the selection', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'hola mundo');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RichTextField(controller: controller, labelText: 'Descripción'),
        ),
      ),
    );
    expect(find.text('Vista previa'), findsNothing);

    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 4);
    await tester.tap(find.byTooltip('Negrita (Ctrl+B)'));
    await tester.pump();
    expect(controller.text, '**hola** mundo');
    expect(find.text('Vista previa'), findsOneWidget);

    await tester.showKeyboard(find.byType(TextField));
    controller.selection = const TextSelection(baseOffset: 9, extentOffset: 14);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyU);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(controller.text, '**hola** __mundo__');
  });
}
