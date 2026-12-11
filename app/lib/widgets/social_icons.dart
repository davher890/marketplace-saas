import 'package:flutter/material.dart';

import '../core/theme.dart';

/// The networks the footer has an icon for. The profiles themselves (name
/// and address) are `siteSocialLinks` in core/site_links.g.dart, generated
/// from shared/site_links.json like the standalone pages' footer.
enum SocialNetwork {
  instagram,
  facebook;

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

/// A simple outline glyph of [network], drawn on a 24×24 grid. The same
/// geometry as the inline SVGs of the standalone pages' footer
/// (`SOCIAL_ICONS` in server/services/seo.ts). Decorative: the link next to
/// it carries the name.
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
    }
  }

  @override
  bool shouldRepaint(_SocialIconPainter oldDelegate) =>
      oldDelegate.network != network || oldDelegate.color != color;
}
