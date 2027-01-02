import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';

class AppIconOption {
  final String key;
  final String label;
  final String aliasSuffix;
  final int previewColor;

  const AppIconOption({
    required this.key,
    required this.label,
    required this.aliasSuffix,
    required this.previewColor,
  });
}

/// Manages Android runtime permissions, live permission status checks,
/// optional coarse-region music suggestions, and 7 selectable launcher icons.
class PermissionsAndIconService {
  static const MethodChannel _iconChannel = MethodChannel('com.matrix.music/icon');

  static const List<AppIconOption> iconOptions = [
    AppIconOption(key: 'default', label: 'Matrix Original', aliasSuffix: 'Default', previewColor: 0xFFE7B98C),
    AppIconOption(key: 'obsidian', label: 'Obsidian', aliasSuffix: 'Obsidian', previewColor: 0xFF222226),
    AppIconOption(key: 'coral', label: 'Coral Glow', aliasSuffix: 'Coral', previewColor: 0xFFE07A5F),
    AppIconOption(key: 'emerald', label: 'Emerald', aliasSuffix: 'Emerald', previewColor: 0xFF52D1A0),
    AppIconOption(key: 'cyan', label: 'Electric Cyan', aliasSuffix: 'Cyan', previewColor: 0xFF63D2FF),
    AppIconOption(key: 'violet', label: 'Soft Violet', aliasSuffix: 'Violet', previewColor: 0xFFB388FF),
    AppIconOption(key: 'gold', label: 'Royal Gold', aliasSuffix: 'Gold', previewColor: 0xFFFFD166),
  ];

  static Future<Map<String, bool>> checkStatuses() async {
    if (kIsWeb || !Platform.isAndroid) {
      return {'audio': false, 'notifications': false, 'location': false};
    }
    final audioOk = (await Permission.audio.isGranted) || (await Permission.storage.isGranted);
    final notifOk = await Permission.notification.isGranted;
    final locOk = await Permission.locationWhenInUse.isGranted;
    return {'audio': audioOk, 'notifications': notifOk, 'location': locOk};
  }

  static Future<bool> requestAudio() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    final st = await Permission.audio.request();
    if (st.isGranted) return true;
    final oldSt = await Permission.storage.request();
    return oldSt.isGranted;
  }

  static Future<bool> requestNotifications() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    return (await Permission.notification.request()).isGranted;
  }

  static Future<bool> requestLocation() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    return (await Permission.locationWhenInUse.request()).isGranted;
  }

  static Future<void> openSystemSettings() async {
    await openAppSettings();
  }

  /// After optional coarse location consent, detects city/region to suggest regional music.
  static Future<Map<String, String>?> detectRegionalMusicHint() async {
    try {
      final res = await http
          .get(Uri.parse('https://ipapi.co/json/'))
          .timeout(const Duration(seconds: 7));
      if (res.statusCode != 200) return null;
      final d = jsonDecode(res.body) as Map<String, dynamic>;
      final region = (d['region'] ?? '').toString().toLowerCase();
      final city = (d['city'] ?? '').toString();
      String lang = 'Telugu';
      if (region.contains('telangana') || region.contains('andhra')) {
        lang = 'Telugu';
      } else if (region.contains('tamil') || region.contains('puducherry')) {
        lang = 'Tamil';
      } else if (region.contains('karnataka')) {
        lang = 'Kannada';
      } else if (region.contains('kerala')) {
        lang = 'Malayalam';
      } else if (region.contains('maharashtra') ||
          region.contains('delhi') ||
          region.contains('uttar pradesh') ||
          region.contains('madhya pradesh') ||
          region.contains('rajasthan') ||
          region.contains('gujarat') ||
          region.contains('bihar') ||
          region.contains('punjab')) {
        lang = 'Hindi';
      } else if ((d['country_code'] ?? '').toString().toUpperCase() != 'IN') {
        lang = 'English';
      }
      return {
        'city': city.isEmpty ? (d['region'] ?? 'Your Area').toString() : city,
        'language': lang,
      };
    } catch (_) {
      return null;
    }
  }

  /// Switches the Android launcher icon using native activity-alias MethodChannel.
  static Future<bool> setLauncherIcon(String aliasKey) async {
    if (kIsWeb || !Platform.isAndroid) return false;
    final opt = iconOptions.firstWhere(
      (o) => o.key == aliasKey,
      orElse: () => iconOptions.first,
    );
    try {
      final ok = await _iconChannel.invokeMethod<bool>('setIcon', {'alias': opt.aliasSuffix});
      return ok == true;
    } catch (_) {
      return false;
    }
  }
}
