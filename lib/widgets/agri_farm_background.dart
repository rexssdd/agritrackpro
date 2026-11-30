import 'dart:math' as math;
import 'package:flutter/material.dart';

/// An offline, resolution-independent farm landscape shared by every route.
/// The decorative layer is isolated so typing and scrolling do not repaint it.
class AgriFarmBackground extends StatelessWidget {
  const AgriFarmBackground(
      {super.key,
      required this.child,
      this.banner = false,
      this.borderRadius = BorderRadius.zero});

  final Widget child;
  final bool banner;
  final BorderRadius borderRadius;

  static Widget appBuilder(BuildContext context, Widget? child) =>
      AgriFarmBackground(child: child ?? const SizedBox.expand());

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: borderRadius,
        child: Stack(fit: StackFit.passthrough, children: [
          Positioned.fill(
              child: IgnorePointer(
                  child: ExcludeSemantics(
            child: RepaintBoundary(
                child: CustomPaint(
                    painter: _FarmPainter(banner: banner), isComplex: true)),
          ))),
          child,
        ]),
      );
}

class _FarmPainter extends CustomPainter {
  const _FarmPainter({required this.banner});
  final bool banner;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;
    final bounds = Offset.zero & size;
    canvas.drawRect(
        bounds,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: banner
                ? const [
                    Color(0xFF073E36),
                    Color(0xFF207D50),
                    Color(0xFF7CAE65)
                  ]
                : const [
                    Color(0xFFF7FAF1),
                    Color(0xFFEDF6E8),
                    Color(0xFFDCECDC)
                  ],
          ).createShader(bounds));

    final sun = Offset(w * .83, h * (banner ? .23 : .17));
    final radius = math.min(w, h) * (banner ? .19 : .13);
    canvas.drawCircle(
        sun,
        radius * 2.5,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFD786).withValues(alpha: banner ? .22 : .14),
              Colors.transparent
            ],
          ).createShader(Rect.fromCircle(center: sun, radius: radius * 2.5)));
    canvas.drawCircle(
        sun,
        radius,
        Paint()
          ..color =
              const Color(0xFFFFE3A0).withValues(alpha: banner ? .65 : .24));

    final horizon = banner ? .56 : .69;
    final backHill = Path()
      ..moveTo(0, h * (horizon + .09))
      ..cubicTo(w * .18, h * (horizon - .13), w * .33, h * (horizon + .03),
          w * .5, h * horizon)
      ..cubicTo(w * .75, h * (horizon - .13), w * .82, h * (horizon - .12), w,
          h * (horizon + .02))
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
        backHill,
        Paint()
          ..color = (banner ? const Color(0xFF8DB877) : const Color(0xFFC3DEC1))
              .withValues(alpha: banner ? .55 : .24));

    final field = Path()
      ..moveTo(0, h * (horizon + .2))
      ..cubicTo(w * .3, h * (horizon - .02), w * .65, h * (horizon + .2), w,
          h * (horizon + .02))
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
        field,
        Paint()
          ..color = (banner ? const Color(0xFF317944) : const Color(0xFFBAD5B0))
              .withValues(alpha: banner ? .8 : .28));

    canvas.save();
    canvas.clipPath(field);
    final rows = Paint()
      ..color = (banner ? const Color(0xFFE0D99B) : const Color(0xFF8FB68B))
          .withValues(alpha: banner ? .28 : .14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = banner ? 1.5 : 1;
    for (var index = -3; index < 12; index++) {
      canvas.drawPath(
          Path()
            ..moveTo(w * .78, h * (horizon + .04))
            ..quadraticBezierTo(w * (.28 + index * .045), h * .81,
                w * (index * .16 - .3), h * 1.1),
          rows);
    }
    canvas.restore();

    final frontHill = Path()
      ..moveTo(0, h * .86)
      ..cubicTo(w * .2, h * .7, w * .39, h * .96, w * .63, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
        frontHill,
        Paint()
          ..color = (banner ? const Color(0xFF0C5839) : const Color(0xFFA8CAA6))
              .withValues(alpha: banner ? .75 : .16));

    // A small farmhouse makes the landscape recognizable without an image asset.
    final unit = math.min(w * .09, h * .13);
    final houseX = w * .83;
    final houseY = h * (horizon + .025);
    final housePaint = Paint()
      ..color = (banner ? const Color(0xFFF1EACB) : const Color(0xFF8BAE87))
          .withValues(alpha: banner ? .58 : .18);
    canvas.drawRect(
        Rect.fromLTWH(houseX - unit / 2, houseY - unit * .68, unit, unit * .68),
        housePaint);
    canvas.drawPath(
        Path()
          ..moveTo(houseX - unit * .65, houseY - unit * .68)
          ..lineTo(houseX, houseY - unit * 1.18)
          ..lineTo(houseX + unit * .65, houseY - unit * .68)
          ..close(),
        housePaint);
    canvas.drawRect(
        Rect.fromLTWH(
            houseX - unit * .12, houseY - unit * .42, unit * .24, unit * .42),
        Paint()
          ..color =
              (banner ? const Color(0xFF245F3D) : const Color(0xFFDCECDC)));

    if (banner) {
      // Keep white banner text readable even where fields and sunlight are bright.
      canvas.drawRect(
          bounds,
          Paint()
            ..shader = LinearGradient(
              colors: [
                const Color(0xFF033D2E).withValues(alpha: .78),
                const Color(0xFF033D2E).withValues(alpha: .18)
              ],
            ).createShader(bounds));
    }
  }

  @override
  bool shouldRepaint(covariant _FarmPainter oldDelegate) =>
      oldDelegate.banner != banner;
}
