import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import '../theme/matrix_theme.dart';

class AppUpdateInfo {
  final String version;
  final String releaseNotes;
  final String apkUrl;
  final String releasePageUrl;

  const AppUpdateInfo({
    required this.version,
    required this.releaseNotes,
    required this.apkUrl,
    required this.releasePageUrl,
  });
}

/// Checks GitHub Releases for a newer Matrix APK, downloads it with a live progress bar,
/// and triggers Android's native install/update prompt (preserving all user data).
class UpdateService {
  static const String currentVersion = '8.5.2';
  static const String githubRepo = 'Karthik407-stack/matrix-v8-flutter';

  static List<int> _parseSemver(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '').split('+').first;
    final parts = cleaned.split('.');
    return [
      parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 0) : 0,
      parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
      parts.length > 2 ? (int.tryParse(parts[2]) ?? 0) : 0,
    ];
  }

  static bool _isNewer(String latestTag, String installed) {
    final a = _parseSemver(latestTag);
    final b = _parseSemver(installed);
    for (var i = 0; i < 3; i++) {
      if (a[i] > b[i]) return true;
      if (a[i] < b[i]) return false;
    }
    return false;
  }

  static Future<AppUpdateInfo?> fetchLatestUpdate() async {
    try {
      final uri = Uri.parse('https://api.github.com/repos/$githubRepo/releases/latest');
      final res = await http.get(
        uri,
        headers: const {'Accept': 'application/vnd.github+json', 'User-Agent': 'MatrixMusic/$currentVersion'},
      ).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final tag = (data['tag_name'] ?? '').toString().trim();
      if (tag.isEmpty || !_isNewer(tag, currentVersion)) return null;

      String apkUrl = '';
      final assets = (data['assets'] as List?) ?? [];
      for (final a in assets) {
        if (a is Map) {
          final name = (a['name'] ?? '').toString().toLowerCase();
          final url = (a['browser_download_url'] ?? '').toString();
          if (name.endsWith('.apk') && url.startsWith('http')) {
            apkUrl = url;
            break;
          }
        }
      }
      if (apkUrl.isEmpty) return null;

      return AppUpdateInfo(
        version: tag,
        releaseNotes: (data['body'] ?? 'Bug fixes and performance improvements.').toString().trim(),
        apkUrl: apkUrl,
        releasePageUrl: (data['html_url'] ?? '').toString(),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> checkAndPrompt(
    BuildContext context, {
    required Color accent,
    bool manual = false,
  }) async {
    if (kIsWeb || !Platform.isAndroid) {
      if (manual && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('In-app APK updates are supported on Android.')),
        );
      }
      return;
    }

    final info = await fetchLatestUpdate();
    if (!context.mounted) return;
    if (info == null) {
      if (manual) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('You are on the latest version (v$currentVersion).'),
            backgroundColor: Color(0xFF28231F),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _UpdateDialog(info: info, accent: accent),
    );
  }
}

class _UpdateDialog extends StatefulWidget {
  final AppUpdateInfo info;
  final Color accent;
  const _UpdateDialog({required this.info, required this.accent});

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _downloading = false;
  double _progress = 0;
  String? _error;

  Future<void> _downloadAndInstall() async {
    setState(() {
      _downloading = true;
      _progress = 0;
      _error = null;
    });
    try {
      final client = http.Client();
      final req = http.Request('GET', Uri.parse(widget.info.apkUrl));
      final streamed = await client.send(req);
      if (streamed.statusCode != 200) {
        client.close();
        throw Exception('Download failed (HTTP ${streamed.statusCode})');
      }

      final total = streamed.contentLength ?? 0;
      final dir = await getTemporaryDirectory();
      final safeTag = widget.info.version.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '');
      final outFile = File('${dir.path}/matrix_$safeTag.apk');
      if (await outFile.exists()) await outFile.delete();

      final sink = outFile.openWrite();
      var received = 0;
      await for (final chunk in streamed.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0 && mounted) {
          setState(() => _progress = (received / total).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
      await sink.close();
      client.close();

      final res = await OpenFilex.open(
        outFile.path,
        type: 'application/vnd.android.package-archive',
      );
      if (res.type != ResultType.done && mounted) {
        setState(() {
          _error = 'Tap again or allow "Install unknown apps" for Matrix: ${res.message}';
          _downloading = false;
        });
        return;
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceAll('Exception: ', '');
          _downloading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1A1715),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Row(
        children: [
          Icon(Icons.system_update_rounded, color: widget.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Update Out • ${widget.info.version}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.info.releaseNotes,
            maxLines: 6,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 13, height: 1.45),
          ),
          if (_downloading) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: _progress > 0 ? _progress : null,
              color: widget.accent,
              backgroundColor: Colors.white12,
            ),
            const SizedBox(height: 6),
            Text(
              _progress > 0
                  ? 'Downloading update... ${(_progress * 100).round()}%'
                  : 'Preparing download...',
              style: const TextStyle(fontSize: 12, color: MatrixTheme.textMuted),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
          ],
        ],
      ),
      actions: [
        if (!_downloading)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Later'),
          ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: widget.accent, foregroundColor: Colors.black),
          onPressed: _downloading ? null : _downloadAndInstall,
          child: Text(_downloading ? 'Downloading...' : 'Update Now', style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
      ],
    );
  }
}
