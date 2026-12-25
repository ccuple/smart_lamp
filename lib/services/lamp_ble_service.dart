import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants.dart';

class LampStatus {
  final int mode;
  final int brightness;
  final int r;
  final int g;
  final int b;
  final int batteryPercent;
  final String? firmwareVersion;

  const LampStatus({
    required this.mode,
    required this.brightness,
    required this.r,
    required this.g,
    required this.b,
    required this.batteryPercent,
    this.firmwareVersion,
  });
}

class CustomModeState {
  final List<int> colors; // 16 значень ARGB (0 = вимкнено)
  final int rotation; // 0..15
  final int autoSpeed; // -100..100

  const CustomModeState({
    required this.colors,
    required this.rotation,
    required this.autoSpeed,
  });
}

class LampBleService {
  static final serviceUuid = Guid(kBleServiceUuid);
  static final mainCharUuid = Guid(kBleCharMainUuid);
  static final otaCharUuid = Guid(kBleCharOtaUuid);

  static const _bondChannel = MethodChannel(kBleBondChannel);

  static const keyLastMac = 'last_connected_mac';
  static const keyAuthToken = 'lamp_auth_token';
  static const _keyCustomLedPrefix = 'custom_led_color_';
  static const _keyCustomRotation = 'custom_led_rotation';
  static const _keyCustomAutoSpeed = 'custom_led_auto_speed';

  BluetoothDevice? _device;
  BluetoothCharacteristic? _mainChar;
  BluetoothCharacteristic? _otaChar;
  StreamSubscription<List<int>>? _notifySub;
  StreamSubscription<BluetoothConnectionState>? _connSub;

  final statusController = StreamController<LampStatus>.broadcast();
  final customStateController = StreamController<CustomModeState>.broadcast();
  final connectionController = StreamController<bool>.broadcast();
  final waitingConfirmController = StreamController<void>.broadcast();
  final pairingSuccessController = StreamController<String>.broadcast();

  bool _isConnected = false;
  bool get isConnected => _isConnected;
  bool get isOtaSupported => _otaChar != null && _isConnected;

  Future<bool> ensurePermissions() async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final status = await Permission.bluetooth.request();
      return status.isGranted || status.isLimited;
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      final results = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.locationWhenInUse,
      ].request();

      final scanOk = results[Permission.bluetoothScan]?.isGranted ?? false;
      final connectOk = results[Permission.bluetoothConnect]?.isGranted ?? false;
      final locOk = results[Permission.locationWhenInUse]?.isGranted ?? false;
      return (scanOk && connectOk) || locOk;
    }

    return true;
  }

  Future<bool> isPaired() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(keyLastMac) ?? '';
    final token = prefs.getString(keyAuthToken) ?? '';
    return id.isNotEmpty && token.isNotEmpty;
  }

  Future<String?> getSavedDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(keyLastMac);
    return (id == null || id.isEmpty) ? null : id;
  }

  Future<void> clearPairingData({bool removeSystemBond = true}) async {
    final prefs = await SharedPreferences.getInstance();
    final savedId = prefs.getString(keyLastMac) ?? '';
    await prefs.remove(keyLastMac);
    await prefs.remove(keyAuthToken);

    if (removeSystemBond &&
        defaultTargetPlatform == TargetPlatform.android &&
        savedId.isNotEmpty) {
      try {
        await _bondChannel.invokeMethod<bool>('removeBond', {'mac': savedId});
      } on PlatformException {
        // Ігноруємо, якщо пара вже видалена системою
      }
    }
  }

  Future<void> connectSavedDevice() async {
    final id = await getSavedDeviceId();
    if (id == null) return;
    final device = BluetoothDevice.fromId(id);
    await connect(
      device,
      autoConnect: defaultTargetPlatform == TargetPlatform.android,
    );
  }

  Future<void> connect(BluetoothDevice device, {bool autoConnect = false}) async {
    _device = device;
    await _connSub?.cancel();
    _connSub = device.connectionState.listen((state) {
      final connected = state == BluetoothConnectionState.connected;
      _isConnected = connected;
      connectionController.add(connected);
    });

    await device.connect(
      autoConnect: autoConnect,
      mtu: defaultTargetPlatform == TargetPlatform.android ? 517 : null,
    );

    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await device.requestMtu(517);
      } catch (_) {
        // Деякі пристрої самі узгоджують MTU під час connect
      }
    }

    final services = await device.discoverServices();
    final service = services.firstWhere((s) => s.uuid == serviceUuid);
    _mainChar = service.characteristics.firstWhere((c) => c.uuid == mainCharUuid);
    _otaChar = service.characteristics
        .cast<BluetoothCharacteristic?>()
        .firstWhere((c) => c?.uuid == otaCharUuid, orElse: () => null);

    await _notifySub?.cancel();
    await _mainChar!.setNotifyValue(true);
    _notifySub = _mainChar!.onValueReceived.listen((bytes) {
      _handleIncoming(device, bytes);
    });

    final prefs = await SharedPreferences.getInstance();
    final savedToken = prefs.getString(keyAuthToken) ?? '';
    if (savedToken.isEmpty) {
      await _mainChar!.write(utf8.encode('PAIR_REQ'), withoutResponse: false);
      waitingConfirmController.add(null);
    } else {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await sendCommand('sync');
    }
  }

  Future<void> _handleIncoming(BluetoothDevice device, List<int> bytes) async {
    if (bytes.isEmpty) return;
    final message = utf8.decode(bytes, allowMalformed: true).trim();
    if (message.isEmpty) return;

    if (message.startsWith('TOKEN:')) {
      final newToken = message.substring(6).trim();
      if (newToken.isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(keyAuthToken, newToken);
        await prefs.setString(keyLastMac, device.remoteId.str);
        pairingSuccessController.add(newToken);
      }
      return;
    }

    if (message.startsWith('M12:')) {
      await _parseMode12State(message.substring(4));
      return;
    }

    final tokens = message.split(',');
    if (tokens.length >= 6) {
      final mode = int.tryParse(tokens[0].trim());
      final brightness = int.tryParse(tokens[1].trim());
      final r = int.tryParse(tokens[2].trim());
      final g = int.tryParse(tokens[3].trim());
      final b = int.tryParse(tokens[4].trim());
      final battery = int.tryParse(tokens[5].trim());
      final fw = tokens.length >= 7 ? tokens[6].trim() : null;

      if (mode != null &&
          brightness != null &&
          r != null &&
          g != null &&
          b != null &&
          battery != null) {
        statusController.add(
          LampStatus(
            mode: mode,
            brightness: brightness,
            r: r,
            g: g,
            b: b,
            batteryPercent: battery,
            firmwareVersion: fw,
          ),
        );
      }
    }
  }

  Future<void> _parseMode12State(String payload) async {
    final parts = payload.split(',');
    if (parts.length < 3) return;
    final rot = int.tryParse(parts[0].trim()) ?? 0;
    final autoSpd = int.tryParse(parts[1].trim()) ?? 0;
    final hexPixels = parts[2].trim();

    final parsed = List<int>.filled(16, 0);
    if (hexPixels.length >= 16 * 6) {
      for (var i = 0; i < 16; i++) {
        final start = i * 6;
        final r = int.tryParse(hexPixels.substring(start, start + 2), radix: 16) ?? 0;
        final g = int.tryParse(hexPixels.substring(start + 2, start + 4), radix: 16) ?? 0;
        final b = int.tryParse(hexPixels.substring(start + 4, start + 6), radix: 16) ?? 0;
        parsed[i] = (r == 0 && g == 0 && b == 0)
            ? 0
            : (0xFF << 24) | (r << 16) | (g << 8) | b;
      }
    }

    await saveCustomState(parsed, rot, autoSpd);
    customStateController.add(
      CustomModeState(
        colors: parsed,
        rotation: ((rot % 16) + 16) % 16,
        autoSpeed: autoSpd.clamp(-100, 100),
      ),
    );
  }

  Future<void> sendCommand(String command) async {
    final char = _mainChar;
    if (char == null) return;
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(keyAuthToken) ?? '';
    final payload = 't:$token|$command';
    await char.write(utf8.encode(payload), withoutResponse: false);
  }

  Future<CustomModeState> loadCustomState() async {
    final prefs = await SharedPreferences.getInstance();
    final colors = List<int>.generate(
      16,
          (i) => prefs.getInt('$_keyCustomLedPrefix$i') ?? 0,
    );
    final rot = prefs.getInt(_keyCustomRotation) ?? 0;
    final autoSpd = prefs.getInt(_keyCustomAutoSpeed) ?? 0;
    return CustomModeState(colors: colors, rotation: rot, autoSpeed: autoSpd);
  }

  Future<void> saveCustomState(
      List<int> colors,
      int rotation,
      int autoSpeed,
      ) async {
    final prefs = await SharedPreferences.getInstance();
    for (var i = 0; i < min(16, colors.length); i++) {
      await prefs.setInt('$_keyCustomLedPrefix$i', colors[i]);
    }
    await prefs.setInt(_keyCustomRotation, ((rotation % 16) + 16) % 16);
    await prefs.setInt(_keyCustomAutoSpeed, autoSpeed.clamp(-100, 100));
  }

  Future<void> setCustomPixelColor(int index, int argb) async {
    if (index < 0 || index >= 16) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('$_keyCustomLedPrefix$index', argb);
    final r = (argb >> 16) & 0xFF;
    final g = (argb >> 8) & 0xFF;
    final b = argb & 0xFF;
    await sendCommand('px:$index,$r,$g,$b');
  }

  Future<void> clearCustomPixel(int index) async {
    if (index < 0 || index >= 16) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('$_keyCustomLedPrefix$index', 0);
    await sendCommand('px:$index,0,0,0');
  }

  Future<void> setCustomRotation(int step) async {
    final normalized = ((step % 16) + 16) % 16;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyCustomRotation, normalized);
    await sendCommand('rot:$normalized');
  }

  Future<void> setCustomAutoSpeed(int speed) async {
    final clamped = speed.clamp(-100, 100);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyCustomAutoSpeed, clamped);
    await sendCommand('arot:$clamped');
  }

  Future<void> clearAllCustomPixels() async {
    final prefs = await SharedPreferences.getInstance();
    for (var i = 0; i < 16; i++) {
      await prefs.setInt('$_keyCustomLedPrefix$i', 0);
    }
    await prefs.setInt(_keyCustomRotation, 0);
    await prefs.setInt(_keyCustomAutoSpeed, 0);
    await sendCommand('pxclr');
  }

  Future<void> sendOtaFirmware(
      Uint8List firmwareBytes,
      void Function(int percent) onProgress,
      ) async {
    final ota = _otaChar;
    final dev = _device;
    if (ota == null || dev == null || !_isConnected) {
      throw Exception('Оновлення по повітрю не підтримується поточною прошивкою');
    }

    await sendCommand('ota:${firmwareBytes.length}');
    await Future<void>.delayed(const Duration(milliseconds: 300));

    final chunkSize = max(20, dev.mtuNow - 3);
    for (var offset = 0; offset < firmwareBytes.length; offset += chunkSize) {
      final end = min(offset + chunkSize, firmwareBytes.length);
      await ota.write(
        firmwareBytes.sublist(offset, end),
        withoutResponse: true,
      );
      final percent = ((end * 100) / firmwareBytes.length).clamp(0, 100).toInt();
      onProgress(percent);
    }
  }

  Future<void> disconnect() async {
    await _notifySub?.cancel();
    _notifySub = null;
    try {
      await _device?.disconnect();
    } catch (_) {}
    _isConnected = false;
    connectionController.add(false);
  }

  Future<void> dispose() async {
    await disconnect();
    await _connSub?.cancel();
    await statusController.close();
    await customStateController.close();
    await connectionController.close();
    await waitingConfirmController.close();
    await pairingSuccessController.close();
  }
}
