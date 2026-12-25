import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../services/lamp_ble_service.dart';
import 'control_screen.dart';
import '../constants.dart';

class PairingScreen extends StatefulWidget {
  final LampBleService bleService;

  const PairingScreen({super.key, required this.bleService});

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glowController;
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<void>? _waitSub;
  StreamSubscription<String>? _pairedSub;

  bool _isScanning = false;
  bool _waitingButton = false;
  String _hint =
      'Затисніть кнопку на світильнику на 10 сек (має плавно дихати синім)';

  @override
  void initState() {
    super.initState();
    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _waitSub = widget.bleService.waitingConfirmController.stream.listen((_) {
      if (!mounted) return;
      setState(() {
        _waitingButton = true;
        _hint =
        'Коротко торкніться сенсорної кнопки на світильнику для підтвердження.';
      });
      _glowController.repeat(reverse: true);
    });

    _pairedSub = widget.bleService.pairingSuccessController.stream.listen((_) {
      if (!mounted) return;
      _glowController.stop();
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => ControlScreen(bleService: widget.bleService),
        ),
      );
    });
  }

  Future<void> _startScan() async {
    if (_isScanning || _waitingButton) {
      await _cancelPairing();
      return;
    }

    final ok = await widget.bleService.ensurePermissions();
    if (!ok) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Потрібні дозволи Bluetooth для пошуку')),
        );
      }
      return;
    }

    final found = <BluetoothDevice>[];
    setState(() => _isScanning = true);
    _glowController.repeat(reverse: true);

    await _scanSub?.cancel();
    _scanSub = FlutterBluePlus.scanResults.listen((results) {
      for (final r in results) {
        final name = r.device.platformName.isNotEmpty
            ? r.device.platformName
            : r.advertisementData.advName;
        if (name.contains(kLampDeviceNameFilter) && !found.contains(r.device)) {
          found.add(r.device);
        }
      }
    });

    await FlutterBluePlus.startScan(timeout: const Duration(seconds: 8));
    await Future<void>.delayed(const Duration(seconds: 4));

    if (!mounted) return;
    if (found.isEmpty) {
      await _cancelPairing();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Світильник не знайдено. Затисніть кнопку на ньому на 10 сек.',
            ),
          ),
        );
      }
      return;
    }

    final chosen = await showDialog<BluetoothDevice>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kCardDark,
        title: const Text(
          'Оберіть ваш нічник Lamp:',
          style: TextStyle(color: Color(0xFFFF9900)),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: found.length,
            itemBuilder: (_, i) {
              final d = found[i];
              final label =
              d.platformName.isNotEmpty ? d.platformName : d.remoteId.str;
              return ListTile(
                leading: Image.asset(
                  'assets/images/ic_lamp.png',
                  width: 32,
                  height: 32,
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Скасувати'),
          ),
        ],
      ),
    );

    await FlutterBluePlus.stopScan();
    setState(() => _isScanning = false);

    if (chosen == null) {
      _glowController.stop();
      return;
    }

    setState(() => _hint = 'Процес може тривати до 30 секунд');
    try {
      await widget.bleService.connect(chosen, autoConnect: false);
    } catch (_) {
      await _cancelPairing();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Не вдалося підключитися. Перевірте, чи дихає лампа синім.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _cancelPairing() async {
    await FlutterBluePlus.stopScan();
    await widget.bleService.clearPairingData();
    await widget.bleService.disconnect();
    _glowController.stop();
    if (mounted) {
      setState(() {
        _isScanning = false;
        _waitingButton = false;
        _hint =
        'Затисніть кнопку на світильнику на 10 сек (має плавно дихати синім)';
      });
    }
  }

  @override
  void dispose() {
    _scanSub?.cancel();
    _waitSub?.cancel();
    _pairedSub?.cancel();
    _glowController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final borderColor =
    _waitingButton ? const Color(0xFF00FF22) : const Color(0xFF0022FF);

    return Scaffold(
      backgroundColor: kBgDark,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const SizedBox(height: 24),
              const Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'SMART',
                      style: TextStyle(color: kAccentBlue),
                    ),
                    TextSpan(
                      text: 'LAMP',
                      style: TextStyle(color: Color(0xFFFF9900)),
                    ),
                    TextSpan(
                      text: ' ✦',
                      style: TextStyle(color: kAccentBlue),
                    ),
                  ],
                ),
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
              const Spacer(),
              AnimatedBuilder(
                animation: _glowController,
                builder: (_, child) {
                  final t = _glowController.value;
                  return Container(
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: t > 0
                          ? [
                        BoxShadow(
                          color: borderColor.withValues(alpha: t * 0.55),
                          blurRadius: 28 * (1 + t * 0.4),
                          spreadRadius: 6 * t,
                        ),
                      ]
                          : null,
                      border: Border.all(
                        color: Color.lerp(
                          const Color(0xFF9E9E9E),
                          borderColor,
                          t,
                        )!,
                        width: 2.5,
                      ),
                      color: kCardDark,
                    ),
                    child: child,
                  );
                },
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _startScan,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        _waitingButton
                            ? 'Натисніть кнопку на лампі 👆'
                            : _isScanning
                            ? 'Пошук...'
                            : 'Знайти світильник',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: kAccentOrange,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const Spacer(),
              Text(
                _hint,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFFF9900),
                  fontSize: 17,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
