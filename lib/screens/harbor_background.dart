import 'dart:ui' as ui;

import 'package:harbor/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Sky fading down into the sea, with a lighthouse beam across the top.
/// Night or day follows the theme. Nothing moves.
class HarborBackground extends StatelessWidget {
  const HarborBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: Theme.of(context).brightness == Brightness.dark
        ? _SkyPainter(
            HarborTheme.sky,
            HarborTheme.sea,
            HarborTheme.lantern.withValues(alpha: 0.16),
          )
        : _SkyPainter(
            HarborTheme.daySky,
            HarborTheme.daySea,
            HarborTheme.sun.withValues(alpha: 0.7),
          ),
    child: child,
  );
}

class _SkyPainter extends CustomPainter {
  const _SkyPainter(this.top, this.bottom, this.light);

  final Color top;
  final Color bottom;
  final Color light;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, bottom],
        ).createShader(rect),
    );

    // The lamp sits up in the top right corner and shines out to the left.
    final lamp = Offset(size.width * 0.95, size.height * 0.02);
    final far = Offset(-size.width * 0.1, size.height * 0.3);
    final beam = Path()
      ..moveTo(lamp.dx, lamp.dy)
      ..lineTo(far.dx, far.dy - size.height * 0.12)
      ..lineTo(far.dx, far.dy + size.height * 0.1)
      ..close();
    canvas.drawPath(
      beam,
      Paint()
        ..shader = ui.Gradient.linear(lamp, far, [
          light,
          light.withValues(alpha: 0),
        ])
        // soft edges, so it reads as light and not a shape
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          size.shortestSide * 0.02,
        ),
    );

    final glow = size.shortestSide * 0.3;
    canvas.drawCircle(
      lamp,
      glow,
      Paint()
        ..shader = ui.Gradient.radial(lamp, glow, [
          light,
          light.withValues(alpha: 0),
        ]),
    );
  }

  @override
  bool shouldRepaint(_SkyPainter oldDelegate) =>
      oldDelegate.top != top ||
      oldDelegate.bottom != bottom ||
      oldDelegate.light != light;
}

/// Small lighthouse for the app bar, drawn to match the app icon.
class LighthouseMark extends StatelessWidget {
  const LighthouseMark({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    // A white tower vanishes against the day sky, so it takes the text color.
    painter: _LighthousePainter(Theme.of(context).colorScheme.onSurface),
  );
}

class _LighthousePainter extends CustomPainter {
  const _LighthousePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 24x24 grid.
    canvas.scale(size.width / 24);
    final body = Paint()..color = color;
    // roof
    canvas.drawPath(
      Path()
        ..moveTo(12, 1.5)
        ..lineTo(16, 5.5)
        ..lineTo(8, 5.5)
        ..close(),
      body,
    );
    // lantern room
    canvas.drawRect(
      const Rect.fromLTWH(9, 5.5, 6, 3.5),
      Paint()..color = HarborTheme.lantern,
    );
    // gallery
    canvas.drawRect(const Rect.fromLTWH(7.5, 9, 9, 1.5), body);
    // tower, wider at the bottom
    canvas.drawPath(
      Path()
        ..moveTo(9, 10.5)
        ..lineTo(15, 10.5)
        ..lineTo(17, 22.5)
        ..lineTo(7, 22.5)
        ..close(),
      body,
    );
    // one blue band across the tower
    canvas.drawPath(
      Path()
        ..moveTo(8.33, 14.5)
        ..lineTo(15.67, 14.5)
        ..lineTo(16.17, 17.5)
        ..lineTo(7.83, 17.5)
        ..close(),
      Paint()..color = HarborTheme.steamBlue,
    );
  }

  @override
  bool shouldRepaint(_LighthousePainter oldDelegate) =>
      oldDelegate.color != color;
}
