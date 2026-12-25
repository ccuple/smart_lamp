import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import '../constants.dart';

class OtaReleaseInfo {
  final String version;
  final String changelog;
  final bool reachable;

  const OtaReleaseInfo({
    required this.version,
    required this.changelog,
    required this.reachable,
  });
}

class OtaService {
  static const _githubBaseUrl =
      'https://github.com';

  Future<String> getAppVersionName() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isNotEmpty) return info.version;
    } catch (_) {}
    return '4.1.1';
  }

  Future<Uri> getDynamicVersionUri() async {
    final ver = await getAppVersionName();
    return Uri.parse('$kGithubBaseUrl$ver/version.txt');
  }

  Future<Uri> getDynamicFirmwareUri() async {
    final ver = await getAppVersionName();
    final formatted = ver.replaceAll('.', '_');
    return Uri.parse('$kGithubBaseUrl$ver/LampNight_v$formatted.ino.bin');
  }

  Future<OtaReleaseInfo> fetchReleaseInfo() async {
    try {
      final uri = await getDynamicVersionUri();
      final response =
      await http.get(uri).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final lines =
        const LineSplitter().convert(utf8.decode(response.bodyBytes));
        final first = lines.isNotEmpty ? lines.first.trim() : '';
        final changelog = lines.length > 1 ? lines.sublist(1).join('\n').trim() : '';
        if (first.isNotEmpty) {
          return OtaReleaseInfo(
            version: first,
            changelog: changelog,
            reachable: true,
          );
        }
      }
    } catch (_) {}
    return const OtaReleaseInfo(
      version: 'Невідомо',
      changelog: '',
      reachable: false,
    );
  }

  Future<Uint8List> downloadFirmware() async {
    final uri = await getDynamicFirmwareUri();
    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Помилка сервера: ${response.statusCode}');
    }
    if (response.bodyBytes.length < 10000) {
      throw Exception('Файл прошивки занадто малий або пошкоджений');
    }
    return response.bodyBytes;
  }

  bool isNewerVersion(String serverVer, String currentVer) {
    try {
      final sParts = serverVer.split('.').map(int.parse).toList();
      final cParts = currentVer.split('.').map(int.parse).toList();
      final maxLen = sParts.length > cParts.length ? sParts.length : cParts.length;
      for (var i = 0; i < maxLen; i++) {
        final s = i < sParts.length ? sParts[i] : 0;
        final c = i < cParts.length ? cParts[i] : 0;
        if (s > c) return true;
        if (s < c) return false;
      }
      return false;
    } on FormatException {
      return serverVer != currentVer;
    }
  }
}
