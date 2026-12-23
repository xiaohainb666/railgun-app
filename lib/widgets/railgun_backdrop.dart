import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

class RailgunBackdrop extends StatelessWidget {
  const RailgunBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _RailgunBackdropPainter(),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _RailgunBackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    final topRightGlow = Paint()
      ..shader = ui.Gradient.radial(
        Offset(size.width * 0.94, size.height * 0.04),
        size.width * 0.92,
        [
          AppColors.electricBlueLight.withValues(alpha: 0.16),
          AppColors.electricBlueLight.withValues(alpha: 0.0),
        ],
      );
    canvas.drawRect(rect, topRightGlow);

    final creamGlow = Paint()
      ..shader = ui.Gradient.radial(
        Offset(size.width * 0.06, size.height * 0.12),
        size.width * 0.7,
        [
          AppColors.cream.withValues(alpha: 0.9),
          AppColors.cream.withValues(alpha: 0.0),
        ],
      );
    canvas.drawRect(rect, creamGlow);

    // A few faint lightning-like polylines; kept deliberately low contrast.
    final boltPaint = Paint()
      ..color = AppColors.electricBlue.withValues(alpha: 0.075)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    _bolt(canvas, size, boltPaint, const [
      Offset(0.78, -0.02),
      Offset(0.88, 0.08),
      Offset(0.83, 0.15),
      Offset(0.98, 0.20),
      Offset(0.92, 0.28),
    ]);
    _bolt(canvas, size, boltPaint, const [
      Offset(0.64, 0.02),
      Offset(0.72, 0.09),
      Offset(0.69, 0.14),
      Offset(0.79, 0.18),
    ]);
    _bolt(canvas, size, boltPaint, const [
      Offset(1.02, 0.35),
      Offset(0.88, 0.40),
      Offset(0.94, 0.46),
      Offset(0.80, 0.53),
    ]);

    final halo = Paint()
      ..color = AppColors.chestnut.withValues(alpha: 0.03)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    canvas.drawCircle(
      Offset(size.width * 0.98, size.height * 0.10),
      size.width * 0.42,
      halo,
    );
  }

  void _bolt(Canvas canvas, Size size, Paint paint, List<Offset> normalized) {
    final path = Path();
    for (var i = 0; i < normalized.length; i++) {
      final p = Offset(
        normalized[i].dx * size.width,
        normalized[i].dy * size.height,
      );
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
