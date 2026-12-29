import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';

// Decorative pieces of the storefront: a sage backdrop with a faint stitched
// texture (the shop embroiders its products), stitched dividers, and the
// staggered reveal used by the product grids. All in the brand palette.

/// Page background: the header's flat sage at the top, so the logo still
/// blends in, fading into lighter sage, with a faint cross-stitch pattern.
class StoreBackdrop extends StatelessWidget {
  const StoreBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.sage, AppColors.sage, AppColors.sageLight],
          stops: [0, 0.18, 1],
        ),
      ),
      child: CustomPaint(painter: const _CrossStitchPainter(), child: child),
    );
  }
}

/// Small, sparse crosses like embroidery on fabric, barely visible.
class _CrossStitchPainter extends CustomPainter {
  const _CrossStitchPainter();

  static const _spacing = 56.0;
  static const _arm = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.forest.withValues(alpha: 0.07)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    for (var y = _spacing / 2, row = 0; y < size.height; y += _spacing, row++) {
      // Every other row shifted half a step: a woven, less gridded look.
      final offset = row.isEven ? 0.0 : _spacing / 2;
      for (var x = offset + _spacing / 2; x < size.width; x += _spacing) {
        canvas
          ..drawLine(
            Offset(x - _arm, y - _arm),
            Offset(x + _arm, y + _arm),
            paint,
          )
          ..drawLine(
            Offset(x - _arm, y + _arm),
            Offset(x + _arm, y - _arm),
            paint,
          );
      }
    }
  }

  @override
  bool shouldRepaint(_CrossStitchPainter oldDelegate) => false;
}

/// A dashed line like a running stitch, with a small heart in the middle.
class StitchDivider extends StatelessWidget {
  const StitchDivider({
    super.key,
    this.width = 180,
    this.color = AppColors.mauve,
  });

  final double width;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: width,
        height: 16,
        child: CustomPaint(painter: _StitchPainter(color)),
      ),
    );
  }
}

class _StitchPainter extends CustomPainter {
  const _StitchPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final mid = size.width / 2;
    final y = size.height / 2;
    const dash = 7.0, gap = 5.0, heartRoom = 14.0;
    for (var x = 0.0; x + dash < mid - heartRoom; x += dash + gap) {
      canvas
        ..drawLine(Offset(x, y), Offset(x + dash, y), paint)
        ..drawLine(
          Offset(size.width - x, y),
          Offset(size.width - x - dash, y),
          paint,
        );
    }
    // Heart: two circles and a triangle.
    final heart = Paint()..color = color;
    const r = 3.2;
    canvas
      ..drawCircle(Offset(mid - r, y - 1.5), r, heart)
      ..drawCircle(Offset(mid + r, y - 1.5), r, heart)
      ..drawPath(
        Path()
          ..moveTo(mid - 2 * r, y - 0.5)
          ..lineTo(mid + 2 * r, y - 0.5)
          ..lineTo(mid, y + 2 * r + 0.5)
          ..close(),
        heart,
      );
  }

  @override
  bool shouldRepaint(_StitchPainter oldDelegate) => oldDelegate.color != color;
}

/// A light panel with a running stitch around it, like a sewn-on label: for
/// something apart from the form or page it sits in.
class StitchedPanel extends StatelessWidget {
  const StitchedPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.sageLight.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(14),
    ),
    child: CustomPaint(
      painter: const _StitchedBorderPainter(),
      child: Padding(padding: const EdgeInsets.all(8), child: child),
    ),
  );
}

class _StitchedBorderPainter extends CustomPainter {
  const _StitchedBorderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.mauve
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(4),
          const Radius.circular(10),
        ),
      );
    const dash = 7.0, gap = 5.0;
    for (final metric in outline.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += dash + gap) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_StitchedBorderPainter oldDelegate) => false;
}

/// The ring that marks the keyboard focus. It takes no space.
class FocusRing extends StatelessWidget {
  const FocusRing({super.key, required this.visible, required this.child});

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

/// Fades and lifts [child] in after [delay]: used for the staggered entrance
/// of product cards. Only opacity and transform change, never the layout, so
/// nothing shifts. Skipped when the system asks for reduced motion.
class Reveal extends StatelessWidget {
  const Reveal({super.key, required this.child, this.delay = Duration.zero});

  final Widget child;
  final Duration delay;

  static const _duration = Duration(milliseconds: 380);

  /// Delay for the [index]th item of a list, capped so long lists don't wait.
  static Duration staggered(int index) =>
      Duration(milliseconds: 60 * math.min(index, 8));

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final total = _duration + delay;
    final start = delay.inMilliseconds / total.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      curve: Interval(start, 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 18 * (1 - t)),
          child: child,
        ),
      ),
    );
  }
}
