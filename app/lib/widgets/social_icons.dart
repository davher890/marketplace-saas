import 'package:flutter/material.dart';

import '../core/theme.dart';

/// The networks there is an icon for: the footer's profiles and WhatsApp,
/// for sharing a product. The profiles themselves (name and address) are
/// `siteSocialLinks` in core/site_links.g.dart, generated from
/// shared/site_links.json like the standalone pages' footer.
enum SocialNetwork {
  instagram,
  facebook,
  whatsapp;

  /// The network for a `siteSocialLinks` name (e.g. `Instagram`), or null
  /// when there is no icon for it.
  static SocialNetwork? named(String name) {
    final key = name.toLowerCase();
    for (final network in values) {
      if (network.name == key) return network;
    }
    return null;
  }
}

/// A simple outline glyph of [network], drawn on a 24×24 grid. Instagram and
/// Facebook have the same geometry as the inline SVGs of the standalone
/// pages' footer (`SOCIAL_ICONS` in server/services/seo.ts). Decorative: the
/// link or button next to it carries the name.
class SocialIcon extends StatelessWidget {
  const SocialIcon(
    this.network, {
    super.key,
    this.size = 20,
    this.color = AppColors.cream,
  });

  final SocialNetwork network;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _SocialIconPainter(network, color)),
      ),
    );
  }
}

class _SocialIconPainter extends CustomPainter {
  const _SocialIconPainter(this.network, this.color);

  final SocialNetwork network;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (network) {
      case SocialNetwork.instagram:
        // Rounded square camera, lens and flash.
        canvas
          ..drawRRect(
            RRect.fromLTRBR(3, 3, 21, 21, const Radius.circular(5.5)),
            stroke,
          )
          ..drawCircle(const Offset(12, 12), 4, stroke)
          ..drawCircle(const Offset(17, 7), 1.1, Paint()..color = color);
      case SocialNetwork.facebook:
        // A circle with the "f" running down to its edge, like the logo.
        canvas
          ..drawCircle(const Offset(12, 12), 9.2, stroke)
          ..drawPath(
            Path()
              ..moveTo(15.5, 7.5)
              ..lineTo(14, 7.5)
              ..arcToPoint(
                const Offset(11.5, 10),
                radius: const Radius.circular(2.5),
                clockwise: false,
              )
              ..lineTo(11.5, 21)
              ..moveTo(9, 13.2)
              ..lineTo(15, 13.2),
            stroke,
          );
      case SocialNetwork.whatsapp:
        // A round speech bubble with its tail down to the left, and the
        // handset inside, filled so it still reads at 20 px.
        canvas
          ..drawPath(
            Path()
              ..moveTo(4.6, 16.3)
              ..lineTo(3.3, 20.7)
              ..lineTo(8.4, 19.8)
              ..arcToPoint(
                const Offset(4.6, 16.3),
                radius: const Radius.circular(8.6),
                largeArc: true,
                clockwise: false,
              )
              ..close(),
            stroke,
          )
          ..drawPath(
            Path()
              ..moveTo(9, 8.4)
              ..relativeCubicTo(0.3, -0.6, 1, -0.6, 1.3, 0)
              ..relativeLineTo(0.6, 1.3)
              ..relativeCubicTo(0.1, 0.3, 0, 0.6, -0.2, 0.8)
              ..relativeLineTo(-0.5, 0.5)
              ..relativeCubicTo(0.6, 1.2, 1.6, 2.2, 2.8, 2.8)
              ..relativeLineTo(0.5, -0.5)
              ..relativeCubicTo(0.2, -0.2, 0.5, -0.3, 0.8, -0.2)
              ..relativeLineTo(1.3, 0.6)
              ..relativeCubicTo(0.6, 0.3, 0.6, 1, 0, 1.3)
              ..relativeCubicTo(-0.9, 0.6, -2, 0.8, -3, 0.3)
              ..relativeCubicTo(-2, -1, -3.6, -2.6, -4.6, -4.6)
              ..relativeCubicTo(-0.5, -1, -0.3, -2.1, 0.3, -3)
              ..close(),
            Paint()..color = color,
          );
    }
  }

  @override
  bool shouldRepaint(_SocialIconPainter oldDelegate) =>
      oldDelegate.network != network || oldDelegate.color != color;
}
