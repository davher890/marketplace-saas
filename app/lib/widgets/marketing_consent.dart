import 'dart:math' as math;
import 'dart:ui' show SemanticsValidationResult;

import 'package:flutter/material.dart';

import '../core/site_pages.dart';
import '../core/theme.dart';
import 'decor.dart';

/// What the customer accepts by ticking [MarketingConsentField]. The API keeps
/// a copy of the accepted text as proof: change both together.
const marketingConsentText =
    'Quiero recibir novedades y ofertas de Doña Galleta por email. '
    'Puedo darme de baja cuando quiera.';

/// What [MarketingQuestionField] asks. The API keeps a copy of the question
/// and of [marketingYesText] as proof: change both together.
const marketingQuestionText =
    '¿Quieres recibir novedades y ofertas de Doña Galleta por email? '
    'Puedes darte de baja cuando quieras.';

/// The answer to [marketingQuestionText] that accepts the emails.
const marketingYesText = 'Sí, quiero';

/// The checkbox to accept the shop's promotional emails, with a link to the
/// privacy policy. The only place that shows [marketingConsentText].
///
/// Consent has to be freely given: whoever shows it starts with [value] false
/// unless the customer had already accepted, and never makes it a condition
/// of anything else. The stitched panel sets it apart from the form's fields.
class MarketingConsentField extends StatelessWidget {
  const MarketingConsentField({
    super.key,
    required this.value,
    required this.onChanged,
    this.busy = false,
    this.note,
    this.detail,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  /// While saving or sending the form: dimmed, and taps do nothing. It keeps
  /// the keyboard focus.
  final bool busy;

  /// Shown above the checkbox, e.g. that it's optional.
  final String? note;

  /// Shown under the text and read as part of the checkbox.
  final Widget? detail;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final note = this.note;
    final text = textTheme.bodyMedium!;
    // The checkbox stays level with the first line, however large the text.
    const textTop = 14.0;
    final firstLine =
        MediaQuery.textScalerOf(context).scale(text.fontSize!) *
        (text.height ?? 1.2);

    return StitchedPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Text(
                note,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.chocolate,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          MergeSemantics(
            child: Semantics(
              checked: value,
              enabled: !busy,
              child: _Tappable(
                onTap: () {
                  if (!busy) onChanged(!value);
                },
                child: AnimatedOpacity(
                  opacity: busy ? 0.55 : 1,
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 150),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Only drawn: the whole row is the control.
                      ExcludeSemantics(
                        child: ExcludeFocus(
                          child: IgnorePointer(
                            child: SizedBox(
                              width: 48,
                              height: math.max(48, 2 * textTop + firstLine),
                              child: Checkbox(value: value, onChanged: (_) {}),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(0, textTop, 12, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(marketingConsentText, style: text),
                              ?detail,
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const Padding(
            // In line with the text next to the checkbox.
            padding: EdgeInsets.only(left: 40),
            child: _PrivacyPolicyLink(),
          ),
        ],
      ),
    );
  }
}

/// Asks whether to send the shop's promotional emails, for forms where an
/// answer is required (sign up). Inside a [Form] it validates like any other
/// field: "Sí" and "No" are both fine, no answer isn't.
///
/// It always starts unanswered, and both answers look the same: nothing may
/// push towards either.
class MarketingQuestionField extends StatefulWidget {
  const MarketingQuestionField({
    super.key,
    required this.onChanged,
    this.busy = false,
  });

  final ValueChanged<bool> onChanged;

  /// While sending the form: dimmed, and the answer can't change.
  final bool busy;

  @override
  State<MarketingQuestionField> createState() => MarketingQuestionFieldState();
}

class MarketingQuestionFieldState extends State<MarketingQuestionField> {
  final _fieldKey = GlobalKey<FormFieldState<bool>>();
  final _errorKey = GlobalKey();
  // The question as a whole: focusing an answer would make it stand out.
  final _group = FocusNode(
    debugLabel: 'marketing question',
    skipTraversal: true,
  );

  @override
  void dispose() {
    _group.dispose();
    super.dispose();
  }

  /// What the [Form] validates.
  FormFieldState<bool>? get field => _fieldKey.currentState;

  /// Brings the error into view, after validating the form, and the keyboard
  /// continues from the question.
  void revealError() {
    _group.requestFocus();
    scrollIntoView(() => _errorKey.currentContext);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final errorColor = Theme.of(context).colorScheme.error;
    return FormField<bool>(
      key: _fieldKey,
      validator: (answer) =>
          answer == null ? 'Elige Sí o No para continuar' : null,
      builder: (field) => StitchedPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RadioGroup<bool>(
              groupValue: field.value,
              onChanged: (answer) {
                if (answer == null || widget.busy) return;
                field.didChange(answer);
                // Answered: the error goes away.
                field.validate();
                widget.onChanged(answer);
              },
              child: Focus(
                focusNode: _group,
                child: Semantics(
                  label: marketingQuestionText,
                  isRequired: true,
                  validationResult: field.hasError
                      ? SemanticsValidationResult.invalid
                      : SemanticsValidationResult.none,
                  child: ListenableBuilder(
                    listenable: _group,
                    builder: (context, child) => _FocusRing(
                      visible:
                          _group.hasPrimaryFocus &&
                          FocusManager.instance.highlightMode ==
                              FocusHighlightMode.traditional,
                      child: child!,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                          // Read as the group's name.
                          child: ExcludeSemantics(
                            child: Text(
                              marketingQuestionText,
                              style: textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                        AnimatedOpacity(
                          opacity: widget.busy ? 0.55 : 1,
                          duration: _motion(context, 150),
                          child: _Answers(enabled: !widget.busy),
                        ),
                        if (field.errorText case final error?)
                          Semantics(
                            key: _errorKey,
                            container: true,
                            // As in the text fields: where it can, the form
                            // announces its first error by itself.
                            liveRegion: !MediaQuery.supportsAnnounceOf(context),
                            child: Container(
                              margin: const EdgeInsets.all(4),
                              padding: const EdgeInsets.all(8),
                              // On the panel's green the red isn't readable
                              // enough.
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.error_outline,
                                    size: 18,
                                    applyTextScaling: true,
                                    color: errorColor,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      error,
                                      style: textTheme.bodySmall?.copyWith(
                                        color: errorColor,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const _PrivacyPolicyLink(),
          ],
        ),
      ),
    );
  }
}

/// "Sí" and "No" side by side, or one above the other when the text is too
/// large. Always the same size.
class _Answers extends StatelessWidget {
  const _Answers({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w600);
    final yes = _Answer(
      value: true,
      text: marketingYesText,
      style: style,
      enabled: enabled,
    );
    final no = _Answer(
      value: false,
      text: 'No, gracias',
      style: style,
      enabled: enabled,
    );
    // The brand's font may arrive later, with another width: measured again,
    // or "No" could take two lines next to a smaller "Sí".
    return ListenableBuilder(
      listenable: PaintingBinding.instance.systemFonts,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          final half = constraints.maxWidth / 2;
          if ([yes, no].every((answer) => answer.widthIn(context) <= half)) {
            return Row(
              children: [
                Expanded(child: yes),
                Expanded(child: no),
              ],
            );
          }
          // As tall as the one that needs more lines.
          return IntrinsicHeight(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: yes),
                Expanded(child: no),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Answer extends StatefulWidget {
  const _Answer({
    required this.value,
    required this.text,
    required this.style,
    required this.enabled,
  });

  final bool value;
  final String text;
  final TextStyle style;
  final bool enabled;

  static const _margin = 4.0, _padding = 10.0, _mark = 20.0, _gap = 8.0;

  /// The width it needs to show the text in one line.
  double widthIn(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width.ceil() + 2 * (_margin + _padding) + _mark + _gap;
  }

  @override
  State<_Answer> createState() => _AnswerState();
}

class _AnswerState extends State<_Answer> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: RawRadio<bool>(
      value: widget.value,
      groupRegistry: RadioGroup.maybeOf<bool>(context),
      enabled: widget.enabled,
      focusNode: _focus,
      autofocus: false,
      toggleable: false,
      mouseCursor: WidgetStateMouseCursor.clickable,
      builder: (context, radio) {
        final selected = radio.states.contains(WidgetState.selected);
        final hovered = radio.states.contains(WidgetState.hovered);
        final duration = _motion(context, 150);
        return _FocusRing(
          visible: radio.states.contains(WidgetState.focused),
          child: Padding(
            padding: const EdgeInsets.all(_Answer._margin),
            child: AnimatedContainer(
              duration: duration,
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(
                horizontal: _Answer._padding,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: hovered ? AppColors.sageLight : AppColors.surface,
                borderRadius: BorderRadius.circular(6),
              ),
              // Drawn on top, so a thicker border doesn't move the text.
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: selected
                      ? AppColors.forest
                      : AppColors.forest.withValues(alpha: 0.35),
                  width: selected ? 2 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: _Answer._mark,
                    height: _Answer._mark,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.forest, width: 2),
                    ),
                    child: AnimatedScale(
                      scale: selected ? 1 : 0,
                      duration: duration,
                      curve: Curves.easeOutBack,
                      child: const SizedBox.square(
                        dimension: 10,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.forest,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: _Answer._gap),
                  Expanded(child: Text(widget.text, style: widget.style)),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Scrolls just enough to show the widget [target] gives, if it's out of view,
/// once the next frame is laid out (e.g. with the errors of a form).
void scrollIntoView(BuildContext? Function() target) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = target();
    if (context == null || !context.mounted) return;
    // Only one of them scrolls.
    for (final policy in const [
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    ]) {
      Scrollable.ensureVisible(
        context,
        duration: _motion(context, 200),
        curve: Curves.easeOutCubic,
        alignmentPolicy: policy,
      );
    }
  });
}

Duration _motion(BuildContext context, int milliseconds) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: milliseconds);

/// Opens the privacy policy without losing what was typed in the form.
class _PrivacyPolicyLink extends StatelessWidget {
  const _PrivacyPolicyLink();

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      link: true,
      label: 'Política de privacidad (se abre en una pestaña nueva)',
      child: _Tappable(
        onTap: () => openSitePageInNewTab('/privacidad'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: ExcludeSemantics(
            child: Text(
              'Política de privacidad',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.forest,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.underline,
                decorationColor: AppColors.forest,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The ring that marks the keyboard focus. It takes no space.
class _FocusRing extends StatelessWidget {
  const _FocusRing({required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(8),
      border: visible ? Border.all(color: AppColors.forest, width: 2) : null,
    ),
    child: child,
  );
}

/// At least 48 px tall, with a clear ring when it has the keyboard focus.
class _Tappable extends StatefulWidget {
  const _Tappable({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Tappable> createState() => _TappableState();
}

class _TappableState extends State<_Tappable> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    // Only keyboard focus shows the ring, as :focus-visible.
    final ring =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: widget.onTap,
        onFocusChange: (value) => setState(() => _focused = value),
        borderRadius: BorderRadius.circular(8),
        // The ring marks the focus: Material's grey made it look disabled.
        focusColor: AppColors.sageLight,
        hoverColor: AppColors.forest.withValues(alpha: 0.06),
        child: _FocusRing(
          visible: ring,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              heightFactor: 1,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
