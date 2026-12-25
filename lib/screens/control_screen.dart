import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/lamp_ble_service.dart';
import '../services/ota_service.dart';
import '../widgets/color_wheel.dart';
import '../widgets/custom_ring_sheet.dart';
import 'pairing_screen.dart';

class _ModeButtonSpec {
  final int modeId;
  final String? assetPath;
  final IconData? fallbackIcon;
  final Color color;
  final double iconSize;
  final bool opensColorPickerOnRepeat;

  const _ModeButtonSpec({
    required this.modeId,
    this.assetPath,
    this.fallbackIcon,
    required this.color,
    this.iconSize = 24,
    this.opensColorPickerOnRepeat = false,
  });
}

class ControlScreen extends StatefulWidget {
  final LampBleService bleService;

  const ControlScreen({super.key, required this.bleService});

  @override
  State<ControlScreen> createState() => _ControlScreenState();
}

class _ControlScreenState extends State<ControlScreen> {
  static const _modes = [
    _ModeButtonSpec(
      modeId: 7,
      fallbackIcon: Icons.palette,
      color: Color(0xFFFF9900),
      iconSize: 32,
    ),
    _ModeButtonSpec(
      modeId: 4,
      assetPath: 'assets/images/ic_stars.png',
      color: Color(0xFF8E24AA),
    ),
    _ModeButtonSpec(
      modeId: 5,
      assetPath: 'assets/images/ic_breath.png',
      color: Color(0xFF00897B),
      opensColorPickerOnRepeat: true,
    ),
    _ModeButtonSpec(
      modeId: 6,
      assetPath: 'assets/images/ic_candle.png',
      color: Color(0xFFF4511E),
      opensColorPickerOnRepeat: true,
    ),
    _ModeButtonSpec(
      modeId: 8,
      assetPath: 'assets/images/ic_meteor.png',
      color: Color(0xFFFFCC00),
      opensColorPickerOnRepeat: true,
    ),
    _ModeButtonSpec(
      modeId: 9,
      assetPath: 'assets/images/ic_police.png',
      color: Color(0xFF2196F3),
    ),
    _ModeButtonSpec(
      modeId: 10,
      assetPath: 'assets/images/ic_rainbow.png',
      color: Color(0xFFE91E63),
    ),
    _ModeButtonSpec(
      modeId: 11,
      assetPath: 'assets/images/ic_gargantua.png',
      color: Color(0xFF37FF00),
      iconSize: 34,
      opensColorPickerOnRepeat: true,
    ),
    _ModeButtonSpec(
      modeId: 12,
      assetPath: 'assets/images/ic_custom.png',
      color: Color(0xFFAFAFAF),
      iconSize: 34,
    ),
  ];


  final _otaService = OtaService();
  StreamSubscription<LampStatus>? _statusSub;
  StreamSubscription<bool>? _connSub;
  StreamSubscription<CustomModeState>? _customSub;

  bool _connected = false;
  bool _batteryCritical = false;
  int _batteryPercent = 0;
  int _currentMode = 1;
  double _brightness = 40;
  Color _currentColor = const Color.fromARGB(255, 255, 140, 30);
  String _firmwareVersion = '1.0';
  bool _updateChecked = false;
  DateTime _lastBrightnessSend = DateTime.fromMillisecondsSinceEpoch(0);

  CustomModeState _customState = CustomModeState(
    colors: List<int>.filled(16, 0),
    rotation: 0,
    autoSpeed: 0,
  );

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _customState = await widget.bleService.loadCustomState();

    _customSub = widget.bleService.customStateController.stream.listen((state) {
      if (mounted) setState(() => _customState = state);
    });

    _connSub = widget.bleService.connectionController.stream.listen((online) {
      if (!mounted) return;
      setState(() {
        _connected = online;
        if (!online) {
          _updateChecked = false;
          _batteryCritical = false;
        }
      });
    });

    _statusSub = widget.bleService.statusController.stream.listen((status) {
      if (!mounted) return;
      setState(() {
        _connected = true;
        _currentMode = status.mode;
        _brightness = status.brightness.clamp(0, 100).toDouble();
        _currentColor = Color.fromARGB(255, status.r, status.g, status.b);
        _batteryPercent = status.batteryPercent;
        _batteryCritical = status.batteryPercent <= 0;
        if (status.firmwareVersion != null &&
            status.firmwareVersion!.isNotEmpty) {
          _firmwareVersion = status.firmwareVersion!;
        }
      });
      if (!_updateChecked) {
        _updateChecked = true;
        _checkAutoUpdate();
      }
    });

    await _attemptConnect();
  }

  Future<void> _attemptConnect() async {
    await widget.bleService.ensurePermissions();
    try {
      await widget.bleService.connectSavedDevice();
    } catch (_) {
      // Користувач може повторити натисканням на кнопку статусу
    }
  }

  Future<void> _checkAutoUpdate() async {
    final release = await _otaService.fetchReleaseInfo();
    if (!mounted || !_connected || !release.reachable) return;
    if (_otaService.isNewerVersion(release.version, _firmwareVersion)) {
      _showOtaDialog(release);
    }
  }

  Future<void> _manualCheckUpdate() async {
    if (!_connected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Спочатку підключіться до світильника')),
      );
      return;
    }
    final release = await _otaService.fetchReleaseInfo();
    if (!mounted) return;
    _showOtaDialog(release);
  }

  void _showOtaDialog(OtaReleaseInfo release) {
    final buffer = StringBuffer()
      ..writeln('Поточна версія лампи: $_firmwareVersion')
      ..write('Версія на сервері: ${release.version}');
    if (release.changelog.isNotEmpty) {
      buffer.write('\n\nЩо нового:\n${release.changelog}');
    }
    if (release.reachable) {
      if (_otaService.isNewerVersion(release.version, _firmwareVersion)) {
        buffer.write('\n\nДоступне нове оновлення! Встановити зараз?');
      } else {
        buffer.write(
          '\n\nУ вас встановлена найновіша версія. Перевстановити примусово?',
        );
      }
    }

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text('Оновлення', style: TextStyle(color: Colors.white)),
        content: Text(
          buffer.toString(),
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Закрити'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _runOta();
            },
            child: const Text('Оновити'),
          ),
        ],
      ),
    );
  }

  Future<void> _runOta() async {
    if (!widget.bleService.isOtaSupported) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Оновлення по повітрю не підтримується поточною прошивкою лампи',
          ),
        ),
      );
      return;
    }

    final progressNotifier = ValueNotifier<String>('Завантаження файлу...');
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          backgroundColor: const Color(0xFF1E1E1E),
          title: const Text(
            'Оновлення прошивки',
            style: TextStyle(color: Colors.white),
          ),
          content: ValueListenableBuilder<String>(
            valueListenable: progressNotifier,
            builder: (_, text, _) =>
                Text(text, style: const TextStyle(color: Colors.white70)),
          ),
        ),
      ),
    );

    try {
      final bytes = await _otaService.downloadFirmware();
      await widget.bleService.sendOtaFirmware(bytes, (percent) {
        progressNotifier.value =
        'Завантаження на світильник: $percent%\nНе вимикайте живлення!';
      });
      _updateChecked = false;
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Оновлення завершено! Світильник перезавантажується.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Помилка оновлення: $e')),
        );
      }
    } finally {
      progressNotifier.dispose();
    }
  }

  Future<void> _confirmUnpair() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text(
          "Відв'язати нічник?",
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          "Бажаєте видалити світильник з пам'яті додатка та скасувати парування?",
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Скасувати'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text("Відв'язати"),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    await widget.bleService.clearPairingData();
    await widget.bleService.disconnect();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => PairingScreen(bleService: widget.bleService),
      ),
    );
  }

  void _openColorPicker() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
            heightFactor: 1,
            child: ColorWheel(
              size: 260,
              onColorChanged: (c) => setState(() => _currentColor = c),
              onColorChangeEnd: (c) {
                final argb = c.toARGB32();
                final r = (argb >> 16) & 0xFF;
                final g = (argb >> 8) & 0xFF;
                final b = argb & 0xFF;
                widget.bleService.sendCommand('c:$r,$g,$b');
              },
            ),
          ),
        ),
      ),
    );
  }

  void _openCustomSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      backgroundColor: const Color(0xFF1E1E1E),
      builder: (_) => CustomRingSheet(
        bleService: widget.bleService,
        initialState: _customState,
      ),
    );
  }

  void _onModeTap(_ModeButtonSpec spec) {
    if (!_connected || _batteryCritical) return;
    if (spec.modeId == 12 && _currentMode == 12) {
      _openCustomSheet();
      return;
    }
    if (spec.opensColorPickerOnRepeat && _currentMode == spec.modeId) {
      _openColorPicker();
      return;
    }
    setState(() => _currentMode = spec.modeId);
    widget.bleService.sendCommand('m:${spec.modeId}');
    if (spec.modeId == 7) {
      _openColorPicker();
    }
  }

  @override
  void dispose() {
    _statusSub?.cancel();
    _connSub?.cancel();
    _customSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controlsEnabled = _connected && !_batteryCritical;
    final statusText = !_connected
        ? 'Очікування світильника...'
        : _batteryCritical
        ? 'АКБ КРИТИЧНО РОЗРЯДЖЕНО! Зарядіть пристрій.'
        : 'Підключено 👍';
    final badgeColor = !_connected || _batteryCritical
        ? const Color(0xFFE53935)
        : const Color(0xFF146ED3);

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                    onLongPress: _manualCheckUpdate,
                    child: const Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'SMART',
                            style: TextStyle(color: Color(0xFF146ED3)),
                          ),
                          TextSpan(
                            text: 'LAMP',
                            style: TextStyle(color: Color(0xFFFF9900)),
                          ),
                          TextSpan(
                            text: ' ✦',
                            style: TextStyle(color: Color(0xFF146ED3)),
                          ),
                        ],
                      ),
                      style:
                      TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                    ),
                  ),
                  GestureDetector(
                    onTap: _attemptConnect,
                    onLongPress: _confirmUnpair,
                    child: Container(
                      width: 60,
                      height: 60,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E1E1E),
                        shape: BoxShape.circle,
                        border: Border.all(color: badgeColor, width: 2),
                      ),
                      child: _connected
                          ? Text(
                        '$_batteryPercent%',
                        style: TextStyle(
                          color: badgeColor,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                          : Icon(Icons.bluetooth, color: badgeColor),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                statusText,
                style: const TextStyle(
                  color: Color(0xFFBBBBBB),
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 64),
              const Text(
                'Яскравість',
                style: TextStyle(color: Color(0xFF888888), fontSize: 14),
              ),
              Slider(
                min: 0,
                max: 100,
                activeColor: _currentColor,
                value: _brightness,
                onChanged: controlsEnabled
                    ? (v) {
                  setState(() => _brightness = v);
                  final now = DateTime.now();
                  if (now.difference(_lastBrightnessSend).inMilliseconds >
                      550) {
                    _lastBrightnessSend = now;
                    widget.bleService.sendCommand('b:${v.round()}');
                  }
                }
                    : null,
                onChangeEnd: controlsEnabled
                    ? (v) => widget.bleService.sendCommand('b:${v.round()}')
                    : null,
              ),
              const SizedBox(height: 24),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: _modes.map((spec) {
                  final isActive = _currentMode == spec.modeId ||
                      (spec.modeId == 7 &&
                          (_currentMode == 1 ||
                              _currentMode == 2 ||
                              _currentMode == 3));
                  return InkWell(
                    customBorder: const CircleBorder(),
                    onTap: controlsEnabled ? () => _onModeTap(spec) : null,
                    child: Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E1E1E),
                        shape: BoxShape.circle,
                        border: isActive && controlsEnabled
                            ? Border.all(color: spec.color, width: 2)
                            : null,
                      ),
                      child: Center(
                        child: spec.assetPath != null
                            ? Image.asset(
                          spec.assetPath!,
                          width: spec.iconSize,
                          height: spec.iconSize,
                          color: controlsEnabled
                              ? spec.color
                              : spec.color.withValues(alpha: 0.35),
                        )
                            : Icon(
                          spec.fallbackIcon,
                          color: controlsEnabled
                              ? spec.color
                              : spec.color.withValues(alpha: 0.35),
                          size: spec.iconSize,
                        ),
                      ),

                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
