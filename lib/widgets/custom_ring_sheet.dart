import 'dart:math';
import 'package:material_ui/material_ui.dart';

import '../services/lamp_ble_service.dart';
import 'color_wheel.dart';

class CustomRingSheet extends StatefulWidget {
  final LampBleService bleService;
  final CustomModeState initialState;

  const CustomRingSheet({
    super.key,
    required this.bleService,
    required this.initialState,
  });

  @override
  State<CustomRingSheet> createState() => _CustomRingSheetState();
}

class _CustomRingSheetState extends State<CustomRingSheet> {
  late List<int> _ledColors;
  late int _rotation;
  late int _autoSpeed;
  Color _brushColor = const Color(0xFFFF9900);
  DateTime _lastRotSend = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastAutoSend = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _ledColors = List<int>.from(widget.initialState.colors);
    _rotation = widget.initialState.rotation;
    _autoSpeed = widget.initialState.autoSpeed;
  }

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.of(context).size.width - 32;
    final containerSize = min(345.0, maxWidth);
    const ledSize = 35.0;
    final radius = (containerSize / 2) - (ledSize / 2) - 2;
    final center = containerSize / 2;

    return Container(
      color: const Color(0xFF1E1E1E),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Налаштування',
                  style: TextStyle(color: Colors.white, fontSize: 16),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: const Color(0xFF2A1B1B),
                    foregroundColor: const Color(0xFFFF5252),
                    side: const BorderSide(color: Color(0xFFE53935), width: 1.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () async {
                    setState(() {
                      _ledColors = List<int>.filled(16, 0);
                      _rotation = 0;
                      _autoSpeed = 0;
                    });
                    await widget.bleService.clearAllCustomPixels();
                    await widget.bleService.setCustomAutoSpeed(0);
                  },
                  child: const Text(
                    'Очистити',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Center(
              child: SizedBox(
                width: containerSize,
                height: containerSize,
                child: Stack(
                  children: [
                    Center(
                      child: ColorWheel(
                        size: containerSize * 0.62,
                        onColorChanged: (c) => _brushColor = c,
                      ),
                    ),
                    for (var i = 0; i < 16; i++)
                      Positioned(
                        left: center +
                            radius *
                                cos((i * (360.0 / 16.0) - 90.0 + 11.25) *
                                    pi /
                                    180.0) -
                            ledSize / 2,
                        top: center +
                            radius *
                                sin((i * (360.0 / 16.0) - 90.0 + 11.25) *
                                    pi /
                                    180.0) -
                            ledSize / 2,
                        child: GestureDetector(
                          onTap: () async {
                            final brushArgb = _brushColor.toARGB32();
                            if (_ledColors[i] == brushArgb) {
                              setState(() => _ledColors[i] = 0);
                              await widget.bleService.clearCustomPixel(i);
                            } else {
                              setState(() => _ledColors[i] = brushArgb);
                              await widget.bleService
                                  .setCustomPixelColor(i, brushArgb);
                            }
                          },
                          child: Container(
                            width: ledSize,
                            height: ledSize,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _ledColors[i] == 0
                                  ? const Color(0xFF333333)
                                  : Color(_ledColors[i]),
                              border: Border.all(
                                color: const Color(0xFF777777),
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Прокрутка по колу: $_rotation',
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
            Slider(
              min: 0,
              max: 15,
              divisions: 15,
              activeColor: const Color(0xFF146ED3),
              value: _rotation.toDouble(),
              onChanged: (v) {
                final step = v.round();
                setState(() => _rotation = step);
                final now = DateTime.now();
                if (now.difference(_lastRotSend).inMilliseconds > 90) {
                  _lastRotSend = now;
                  widget.bleService.setCustomRotation(step);
                }
              },
              onChangeEnd: (v) =>
                  widget.bleService.setCustomRotation(v.round()),
            ),
            Text(
              _autoSpeed == 0
                  ? 'Автопрокрутка: Вимкнено (0)'
                  : 'Швидкість обертання: $_autoSpeed',
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
            Slider(
              min: -100,
              max: 100,
              activeColor: const Color(0xFFFF9900),
              value: _autoSpeed.toDouble(),
              onChanged: (v) {
                var speed = v.round();
                if (speed.abs() <= 3) speed = 0;
                setState(() => _autoSpeed = speed);
                final now = DateTime.now();
                if (now.difference(_lastAutoSend).inMilliseconds > 90) {
                  _lastAutoSend = now;
                  widget.bleService.setCustomAutoSpeed(speed);
                }
              },
              onChangeEnd: (v) {
                var speed = v.round();
                if (speed.abs() <= 3) speed = 0;
                setState(() => _autoSpeed = speed);
                widget.bleService.setCustomAutoSpeed(speed);
              },
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('◀ Вліво', style: TextStyle(color: Colors.grey)),
                GestureDetector(
                  onTap: () {
                    setState(() => _autoSpeed = 0);
                    widget.bleService.setCustomAutoSpeed(0);
                  },
                  child: const Text(
                    '0',
                    style: TextStyle(
                      color: Color(0xFFFF9900),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Text('Вправо ▶', style: TextStyle(color: Colors.grey)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
