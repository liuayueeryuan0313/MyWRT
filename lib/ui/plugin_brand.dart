import 'package:flutter/widgets.dart';

class PluginMonogram extends StatelessWidget {
  const PluginMonogram({
    super.key,
    required this.id,
    this.size = 20,
    this.color = const Color(0xFFFFFFFF),
  });
  final String id;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size * 1.32),
    painter: _PluginMark(id == 'momo', color),
  );
}

class _PluginMark extends CustomPainter {
  const _PluginMark(this.momo, this.color);
  final bool momo;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 28);
    final stroke = Paint()
      ..color = color
      ..strokeWidth = 2.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (momo) {
      final peach = Path()
        ..moveTo(14, 9)
        ..cubicTo(3, 2, -2, 19, 14, 25)
        ..cubicTo(30, 19, 25, 2, 14, 9)
        ..quadraticBezierTo(17, 13, 14, 17);
      canvas.drawPath(peach, stroke);
      canvas.drawPath(
        Path()
          ..moveTo(14, 6)
          ..quadraticBezierTo(16, 1, 22, 2)
          ..quadraticBezierTo(20, 6, 14, 6),
        Paint()..color = color,
      );
    } else {
      final route = Path()
        ..moveTo(5, 20)
        ..lineTo(5, 5)
        ..lineTo(23, 23)
        ..lineTo(23, 8);
      canvas.drawPath(route, stroke);
      for (final point in [const Offset(5, 21), const Offset(23, 7)]) {
        canvas.drawCircle(point, 3.4, Paint()..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(_PluginMark old) => old.momo != momo || old.color != color;
}
