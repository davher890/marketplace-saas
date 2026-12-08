import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Product descriptions with basic formatting, kept as a tiny Markdown subset:
/// `**negrita**`, `*cursiva*`, `__subrayado__`, and `\*`, `\_`, `\\` for a
/// literal `*`, `_` or `\`. A marker without its closing pair is shown as
/// typed, so descriptions written as plain text look the same.
///
/// The server parses it the same way (`server/services/richText.ts`): keep
/// both in step.

/// A run of text with one style.
@immutable
class RichRun {
  const RichRun(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.underline = false,
  });

  final String text;
  final bool bold;
  final bool italic;
  final bool underline;

  bool sameStyle(RichRun other) =>
      bold == other.bold &&
      italic == other.italic &&
      underline == other.underline;

  @override
  bool operator ==(Object other) =>
      other is RichRun && other.text == text && sameStyle(other);

  @override
  int get hashCode => Object.hash(text, bold, italic, underline);

  @override
  String toString() =>
      'RichRun(${[if (bold) 'b', if (italic) 'i', if (underline) 'u'].join()} "$text")';
}

enum RichFormat {
  bold('**'),
  italic('*'),
  underline('__');

  const RichFormat(this.marker);

  final String marker;
}

class _Token {
  const _Token.text(this.text) : format = null;
  const _Token.marker(RichFormat this.format) : text = '';

  final String text;
  final RichFormat? format;
}

List<_Token> _tokenize(String source) {
  final tokens = <_Token>[];
  final text = StringBuffer();
  void flush() {
    if (text.isNotEmpty) tokens.add(_Token.text(text.toString()));
    text.clear();
  }

  for (var i = 0; i < source.length; i++) {
    final c = source[i];
    final next = i + 1 < source.length ? source[i + 1] : null;
    if (c == r'\' && (next == '*' || next == '_' || next == r'\')) {
      text.write(next);
      i++;
    } else if (c == '*' && next == '*') {
      flush();
      tokens.add(const _Token.marker(RichFormat.bold));
      i++;
    } else if (c == '_' && next == '_') {
      flush();
      tokens.add(const _Token.marker(RichFormat.underline));
      i++;
    } else if (c == '*') {
      flush();
      tokens.add(const _Token.marker(RichFormat.italic));
    } else {
      text.write(c);
    }
  }
  flush();
  return tokens;
}

/// [source] split into runs of the same style. Unpaired markers stay as text.
List<RichRun> parseRichText(String? source) {
  final tokens = _tokenize(source ?? '');
  // Each format's markers pair up in order; an odd one out is plain text.
  final counts = {for (final f in RichFormat.values) f: 0};
  for (final t in tokens) {
    if (t.format != null) counts[t.format!] = counts[t.format!]! + 1;
  }
  final seen = {for (final f in RichFormat.values) f: 0};
  final on = {for (final f in RichFormat.values) f: false};
  final runs = <RichRun>[];
  void push(String text) {
    final run = RichRun(
      text,
      bold: on[RichFormat.bold]!,
      italic: on[RichFormat.italic]!,
      underline: on[RichFormat.underline]!,
    );
    if (runs.isNotEmpty && runs.last.sameStyle(run)) {
      final last = runs.removeLast();
      runs.add(
        RichRun(
          last.text + text,
          bold: last.bold,
          italic: last.italic,
          underline: last.underline,
        ),
      );
    } else {
      runs.add(run);
    }
  }

  for (final t in tokens) {
    final format = t.format;
    if (format == null) {
      push(t.text);
    } else if (counts[format]!.isOdd && seen[format] == counts[format]! - 1) {
      push(format.marker);
    } else {
      seen[format] = seen[format]! + 1;
      on[format] = !on[format]!;
    }
  }
  return runs.where((r) => r.text.isNotEmpty).toList();
}

/// [source] without formatting marks.
String richPlainText(String? source) =>
    parseRichText(source).map((r) => r.text).join();

/// [source] as styled spans on top of [style].
TextSpan richTextSpan(String? source, {TextStyle? style}) => TextSpan(
  style: style,
  children: [
    for (final run in parseRichText(source))
      TextSpan(
        text: run.text,
        style: TextStyle(
          fontWeight: run.bold ? FontWeight.bold : null,
          fontStyle: run.italic ? FontStyle.italic : null,
          decoration: run.underline ? TextDecoration.underline : null,
        ),
      ),
  ],
);

/// A formatted description (see [parseRichText]).
class RichDescription extends StatelessWidget {
  const RichDescription(this.text, {super.key, this.style, this.textAlign});

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) =>
      Text.rich(richTextSpan(text, style: style), textAlign: textAlign);
}

/// Number of `*` right before [index] in [text].
int _starsBefore(String text, int index) {
  var n = 0;
  while (index - n - 1 >= 0 && text[index - n - 1] == '*') {
    n++;
  }
  return n;
}

/// Number of `*` from [index] on in [text].
int _starsAfter(String text, int index) {
  var n = 0;
  while (index + n < text.length && text[index + n] == '*') {
    n++;
  }
  return n;
}

/// Whether [format]'s markers sit right outside [start]..[end] in [text].
bool _wrapped(String text, int start, int end, RichFormat format) {
  if (format == RichFormat.underline) {
    return start >= 2 &&
        end + 2 <= text.length &&
        text.substring(start - 2, start) == '__' &&
        text.substring(end, end + 2) == '__';
  }
  final before = _starsBefore(text, start);
  final after = _starsAfter(text, end);
  // `**` is bold, `*` italic, `***` both.
  bool has(int stars) => format == RichFormat.bold
      ? stars == 2 || stars == 3
      : stars == 1 || stars == 3;
  return has(before) && has(after);
}

/// [value] with [format] turned on or off for the selected text. With nothing
/// selected it inserts an empty pair and puts the cursor between.
TextEditingValue toggleRichFormat(TextEditingValue value, RichFormat format) {
  final text = value.text;
  final selection = value.selection;
  if (!selection.isValid) return value;
  final marker = format.marker;
  final m = marker.length;
  var start = selection.start;
  var end = selection.end;

  // Selected text that includes its own markers: select inside them instead.
  if (end - start >= 2 * m &&
      _wrapped(text, start + m, end - m, format) &&
      // Italic inside bold-only `**x**` must not count as `*`-wrapped.
      (format != RichFormat.italic ||
          _starsAfter(text, start) != 2 ||
          _starsBefore(text, end) != 2)) {
    start += m;
    end -= m;
  }

  if (_wrapped(text, start, end, format)) {
    // Bold/italic markers are taken from the inside of a `***` run.
    final newText =
        text.substring(0, start - m) +
        text.substring(start, end) +
        text.substring(end + m);
    return TextEditingValue(
      text: newText,
      selection: TextSelection(baseOffset: start - m, extentOffset: end - m),
    );
  }

  final newText =
      text.substring(0, start) +
      marker +
      text.substring(start, end) +
      marker +
      text.substring(end);
  return TextEditingValue(
    text: newText,
    selection: TextSelection(baseOffset: start + m, extentOffset: end + m),
  );
}

/// A multi-line field for a formatted description, with B / I / U buttons
/// and Ctrl/⌘+B, I, U, and a preview of the result.
class RichTextField extends StatelessWidget {
  const RichTextField({
    super.key,
    required this.controller,
    this.labelText,
    this.maxLines = 5,
  });

  final TextEditingController controller;
  final String? labelText;
  final int maxLines;

  void _apply(RichFormat format) {
    controller.value = toggleRichFormat(controller.value, format);
  }

  @override
  Widget build(BuildContext context) {
    final shortcuts = <ShortcutActivator, VoidCallback>{
      for (final (key, format) in [
        (LogicalKeyboardKey.keyB, RichFormat.bold),
        (LogicalKeyboardKey.keyI, RichFormat.italic),
        (LogicalKeyboardKey.keyU, RichFormat.underline),
      ]) ...{
        SingleActivator(key, control: true): () => _apply(format),
        SingleActivator(key, meta: true): () => _apply(format),
      },
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Negrita (Ctrl+B)',
              icon: const Icon(Icons.format_bold),
              onPressed: () => _apply(RichFormat.bold),
            ),
            IconButton(
              tooltip: 'Cursiva (Ctrl+I)',
              icon: const Icon(Icons.format_italic),
              onPressed: () => _apply(RichFormat.italic),
            ),
            IconButton(
              tooltip: 'Subrayado (Ctrl+U)',
              icon: const Icon(Icons.format_underlined),
              onPressed: () => _apply(RichFormat.underline),
            ),
          ],
        ),
        CallbackShortcuts(
          bindings: shortcuts,
          child: TextFormField(
            controller: controller,
            decoration: InputDecoration(
              labelText: labelText,
              helperText:
                  'Selecciona texto y pulsa B, I o U: **negrita**, *cursiva*, __subrayado__',
              helperMaxLines: 2,
            ),
            maxLines: maxLines,
          ),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final runs = parseRichText(value.text);
            if (!runs.any((r) => r.bold || r.italic || r.underline)) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Vista previa',
                  border: OutlineInputBorder(),
                ),
                child: RichDescription(value.text),
              ),
            );
          },
        ),
      ],
    );
  }
}
