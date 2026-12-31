import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

class Wave extends CustomPainter {
  final List<int> values;
  final Color color;
  Wave(this.values, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final peak = values.fold(1, math.max);
    final stroke = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final bounds = Offset.zero & size;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1),
          y = size.height - 2 - (size.height - 6) * values[i] / peak;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.30),
            color.withValues(alpha: 0.015),
          ],
        ).createShader(bounds),
    );
    canvas.drawPath(path, stroke);
  }

  @override
  bool shouldRepaint(Wave old) => true;
}

class SignalField extends CustomPainter {
  final bool active;
  SignalField(this.active);
  @override
  void paint(Canvas c, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (int j = 0; j < 11; j++) {
      final r = 72.0 + j * 11;
      line.color = (active ? const Color(0xff87ffda) : const Color(0xff91c4e9))
          .withValues(alpha: (11 - j) * 0.018);
      c.drawCircle(center, r, line);
    }
    line.color = Colors.white24;
    line.strokeWidth = 2;
    for (int i = 0; i < 48; i++) {
      final a = math.pi * i / 24;
      final u = Offset(math.cos(a), math.sin(a));
      c.drawLine(center + u * 77, center + u * (i % 4 == 0 ? 83 : 79), line);
    }
  }

  @override
  bool shouldRepaint(SignalField old) => active != old.active;
}

class Metric extends StatelessWidget {
  final String label, value;
  final IconData icon;
  const Metric(this.label, this.value, this.icon, {super.key});
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: colors.primary),
        const SizedBox(height: 5),
        Text(
          label,
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            textDirection: TextDirection.ltr,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
