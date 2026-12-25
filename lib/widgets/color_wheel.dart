import 'dart:math';
import 'package:material_ui/material_ui.dart';

class ColorWheel extends StatelessWidget {
  final double size;
  final ValueChanged<Color> onColorChanged;
  final ValueChanged<Color>? onColorChangeEnd;

  const ColorWheel({
    super.key,
    required this.size,
    required this.onColorChanged,
    this.onColorChangeEnd,
  });

  Color _colorAt(Offset localPosition) {
    final radius = size / 2;
    final dx = localPosition.dx - radius;
    final dy = localPosition.dy - radius;
    final dist = min(sqrt(dx * dx + dy * dy), radius);
    final angleDeg = (atan2(dy, dx) * 180 / pi + 360) % 360;
    final sat = (dist / radius).clamp(0.0, 1.0);
    return HSVColor.fromAHSV(1.0, angleDeg, sat, 1.0).toColor();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanStart: (d) => onColorChanged(_colorAt(d.localPosition)),
      onPanUpdate: (d) => onColorChanged(_colorAt(d.localPosition)),
      onPanEnd: (d) => onColorChangeEnd?.call(_colorAt(d.localPosition)),
      onTapUp: (d) {
        final c = _colorAt(d.localPosition);
        onColorChanged(c);
        onColorChangeEnd?.call(c);
      },
      child: ClipOval(
        child: Image.asset(
          'assets/images/color_wheel.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}
