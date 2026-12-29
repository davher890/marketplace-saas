import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/site_pages.dart';
import '../core/theme.dart';
import 'decor.dart';

/// What the customer accepts by ticking [MarketingConsentField]. The API keeps
/// a copy of the accepted text as proof: change both together.
const marketingConsentText =
    'Quiero recibir novedades y ofertas de Doña Galleta por email. '
    'Puedo darme de baja cuando quiera.';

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
          Padding(
            // In line with the text next to the checkbox.
            padding: const EdgeInsets.only(left: 40),
            child: MergeSemantics(
              child: Semantics(
                link: true,
                label: 'Política de privacidad (se abre en una pestaña nueva)',
                child: _Tappable(
                  // A new tab, so what was typed in the form isn't lost.
                  onTap: () => openSitePageInNewTab('/privacidad'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: ExcludeSemantics(
                      child: Text(
                        'Política de privacidad',
                        style: textTheme.bodyMedium?.copyWith(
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
            ),
          ),
        ],
      ),
    );
  }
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
    final radius = BorderRadius.circular(8);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: widget.onTap,
        onFocusChange: (value) => setState(() => _focused = value),
        borderRadius: radius,
        // The ring marks the focus: Material's grey made it look disabled.
        focusColor: AppColors.sageLight,
        hoverColor: AppColors.forest.withValues(alpha: 0.06),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: radius,
            border: ring ? Border.all(color: AppColors.forest, width: 2) : null,
          ),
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
