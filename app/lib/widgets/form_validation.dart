import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

/// Validates [form] and returns whether everything is right. When it isn't,
/// the first field with an error, from top to bottom, scrolls into view and
/// gets the keyboard focus.
///
/// The [Form] itself announces the error to screen readers.
bool validateForm(FormState form) {
  final invalid = form.validateGranularly();
  if (invalid.isEmpty) return true;
  // Not `invalid.first`: a form lists its fields in the order they were added,
  // so one that appears later comes last wherever it is on the screen.
  final first = _search(
    form.context,
    (element) => element is StatefulElement && invalid.contains(element.state)
        ? element
        : null,
  );
  if (first != null) _reveal(first);
  return false;
}

void _reveal(BuildContext field) {
  final focus = _search(
    field,
    (element) => switch (element.widget) {
      Focus(:final focusNode?) when focusNode.canRequestFocus => focusNode,
      _ => null,
    },
  );
  final hasKeyboard =
      focus?.context?.findAncestorWidgetOfExactType<EditableText>() != null &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  final binding = WidgetsBinding.instance;
  void focusAndScroll() {
    focus?.requestFocus();
    // The focused text field scrolls too, only to show its cursor. Focus
    // changes in a microtask, so this one runs after it and wins: the label and
    // the error have to be seen as well.
    scheduleMicrotask(
      () => binding
        ..addPostFrameCallback((_) => _scrollTo(field, nearTop: hasKeyboard))
        ..scheduleFrame(),
    );
  }

  // With a screen reader on the web, the browser takes the focus away, in a
  // timer after the frame, from the field that had it before the button: this
  // one runs after that timer. Otherwise at once: Safari on iOS only opens the
  // keyboard within the tap.
  if (kIsWeb && SemanticsBinding.instance.semanticsEnabled) {
    binding.addPostFrameCallback(
      (_) => Timer.run(() {
        if (field.mounted) focusAndScroll();
      }),
    );
  } else {
    focusAndScroll();
  }
}

/// Scrolls just enough to show the whole [field], if it's out of view. With
/// [nearTop], up to where the on-screen keyboard won't cover its error.
void _scrollTo(BuildContext field, {required bool nearTop}) {
  if (!field.mounted) return;
  final viewport = Scrollable.maybeOf(field)?.position.viewportDimension;
  if (viewport == null) return;

  final Size(:width, :height) = field.size!;
  final spare = viewport - height;
  // Room for the floating label, half of it above the field, and for the
  // cursor's own margin: with less, typing would scroll a little more.
  final margin = math.min(
    MediaQuery.textScalerOf(field).scale(12),
    math.max(0.0, spare / 2),
  );
  final target = switch (spare) {
    // It doesn't fit: the end is where the error is.
    < 0 => Rect.fromLTWH(0, spare.abs(), width, viewport),
    // As tall as the screen, so there's only one place for it.
    _ when nearTop => Rect.fromLTWH(
      0,
      -math.max(margin, spare * 0.1),
      width,
      viewport,
    ),
    _ => Rect.fromLTWH(0, -margin, width, height + 2 * margin),
  };
  field.findRenderObject()!.showOnScreen(
    rect: target,
    duration: MediaQuery.disableAnimationsOf(field)
        ? Duration.zero
        : const Duration(milliseconds: 200),
    curve: Curves.easeOutCubic,
  );
}

/// The first result of [match] under [root], in reading order.
T? _search<T extends Object>(
  BuildContext root,
  T? Function(Element element) match,
) {
  T? found;
  void visit(Element element) {
    if (found != null) return;
    found = match(element);
    if (found == null) element.visitChildElements(visit);
  }

  root.visitChildElements(visit);
  return found;
}
