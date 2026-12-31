import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

/// Handles local persistence, MongoDB Atlas cloud sync (via Render backend),
/// salted-hash authentication (never stores plaintext passwords),
/// and unlimited CSV / TXT / HTTP JSON playlist import & export.
class SyncAndIoService {
  static const _kSettings = 'matrix_v8_settings';
  static const _kPlaylists = 'matrix_v8_playlists';
  static const _kLiked = 'matrix_v8_liked';
  static const _kEmail = 'matrix_v8_email';
  static const _kUserId = 'matrix_v8_user_id';
  static const _kLogs = 'matrix_v8_logs';

  static Future<MatrixSettings> loadSettings() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_kSettings);
    if (raw == null || raw.isEmpty) return MatrixSettings();
    try {
      return MatrixSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return MatrixSettings();
    }
  }

  static Future<void> saveSettings(MatrixSettings s) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_kSettings, jsonEncode(s.toJson()));
  }

  static Future<List<PlaylistItem>> loadPlaylists() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_kPlaylists);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => PlaylistItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> savePlaylists(List<PlaylistItem> pls) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      _kPlaylists,
      jsonEncode(pls.map((p) => p.toJson()).toList()),
    );
  }

  static Future<Set<String>> loadLikedIds() async {
    final sp = await SharedPreferences.getInstance();
    return (sp.getStringList(_kLiked) ?? []).toSet();
  }

  static Future<void> saveLikedIds(Set<String> ids) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setStringList(_kLiked, ids.toList());
  }

  static Future<List<String>> loadLogs() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getStringList(_kLogs) ?? [];
  }

  static Future<void> appendLog(String msg) async {
    final sp = await SharedPreferences.getInstance();
    final logs = List<String>.from(sp.getStringList(_kLogs) ?? []);
    final ts = DateTime.now().toIso8601String().substring(11, 19);
    logs.insert(0, '[$ts] $msg');
    if (logs.length > 150) logs.removeRange(150, logs.length);
    await sp.setStringList(_kLogs, logs);
  }

  static Future<Map<String, String?>> loadAuth() async {
    final sp = await SharedPreferences.getInstance();
    return {'email': sp.getString(_kEmail), 'userId': sp.getString(_kUserId)};
  }

  /// Signs in against the MongoDB Atlas Render backend using a separate Matrix password
  /// (hashed client-side too before transmission for extra safety).
  static Future<String> loginWithBackend({
    required String backendUrl,
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final clientHash = sha256.convert(utf8.encode('matrix_v8:$cleanEmail:$password')).toString();
    final uri = Uri.parse('${backendUrl.replaceAll(RegExp(r'/$'), '')}/api/auth/login');
    final res = await http
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'identifier': cleanEmail,
            'password': clientHash,
            'displayName': cleanEmail.split('@').first,
          }),
        )
        .timeout(const Duration(seconds: 20));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 400 || data['ok'] != true) {
      throw Exception(data['error'] ?? 'Sign-in failed (${res.statusCode})');
    }
    final userId = (data['userId'] ?? cleanEmail).toString();
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_kEmail, cleanEmail);
    await sp.setString(_kUserId, userId);
    return userId;
  }

  static Future<void> logout() async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_kEmail);
    await sp.remove(_kUserId);
  }

  static Future<void> syncToCloud({
    required String backendUrl,
    required String userId,
    required MatrixSettings settings,
    required List<PlaylistItem> playlists,
    required Set<String> likedIds,
  }) async {
    final uri = Uri.parse(
      '${backendUrl.replaceAll(RegExp(r'/$'), '')}/api/user/${Uri.encodeComponent(userId)}/state',
    );
    await http
        .put(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'settings': settings.toJson(),
            'playlists': playlists.map((p) => p.toJson()).toList(),
            'likedIds': likedIds.toList(),
            'updatedAt': DateTime.now().toIso8601String(),
          }),
        )
        .timeout(const Duration(seconds: 15));
  }

  // ---------- Unlimited CSV / TXT / HTTP JSON Import & Export ----------

  static String exportPlaylistCsv(PlaylistItem pl) {
    final buf = StringBuffer('Title,Artist,Album,Composer,Language,DurationSec,StreamUrl\n');
    for (final t in pl.tracks) {
      String esc(String s) => '"${s.replaceAll('"', '""')}"';
      buf.writeln(
        '${esc(t.title)},${esc(t.artist)},${esc(t.album)},${esc(t.composer)},${esc(t.language)},${t.durationSec},${esc(t.streamUrl ?? '')}',
      );
    }
    return buf.toString();
  }

  static String exportPlaylistTxt(PlaylistItem pl) {
    return pl.tracks.map((t) => '${t.title} - ${t.artist}').join('\n');
  }

  static String exportPlaylistJson(PlaylistItem pl) {
    return const JsonEncoder.withIndent('  ').convert(pl.toJson());
  }

  static Future<File> writeExportFile(String filename, String contents) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$filename');
    return file.writeAsString(contents, encoding: utf8);
  }

  /// Imports unlimited songs from CSV (including Exportify), TXT ("Title - Artist"), or JSON.
  static PlaylistItem parseImportedContent(String name, String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic> && decoded['tracks'] is List) {
        return PlaylistItem.fromJson({...decoded, 'name': name});
      }
      if (decoded is List) {
        final tracks = decoded
            .whereType<Map>()
            .map((m) => Track.fromJson(Map<String, dynamic>.from(m)))
            .toList();
        return PlaylistItem(
          id: 'pl_${DateTime.now().millisecondsSinceEpoch}',
          name: name,
          tracks: tracks,
        );
      }
    }

    final lines = trimmed
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final tracks = <Track>[];
    final isCsv = lines.isNotEmpty && lines.first.contains(',');

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (i == 0 && isCsv && line.toLowerCase().contains('title') || line.toLowerCase().startsWith('track name')) {
        continue;
      }
      if (isCsv) {
        final cols = _splitCsvLine(line);
        final title = cols.isNotEmpty ? cols[0].trim() : '';
        final artist = cols.length > 1 ? cols[1].trim() : 'Unknown Artist';
        final album = cols.length > 2 ? cols[2].trim() : 'Imported';
        final url = cols.length > 6 && cols[6].startsWith('http') ? cols[6].trim() : null;
        if (title.isNotEmpty) {
          tracks.add(Track(
            id: 'imp_${DateTime.now().millisecondsSinceEpoch}_$i',
            title: title,
            artist: artist,
            album: album,
            streamUrl: url,
            source: url != null ? 'http' : 'imported',
          ));
        }
      } else {
        final parts = line.split(RegExp(r'\s*[-–—]\s*'));
        final title = parts.first.trim();
        final artist = parts.length > 1 ? parts.sublist(1).join(' - ').trim() : 'Unknown Artist';
        if (title.isNotEmpty) {
          tracks.add(Track(
            id: 'imp_${DateTime.now().millisecondsSinceEpoch}_$i',
            title: title,
            artist: artist,
            album: name,
            source: 'imported',
          ));
        }
      }
    }

    return PlaylistItem(
      id: 'pl_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      tracks: tracks,
    );
  }

  static Future<PlaylistItem> importFromHttpUrl(String name, String url) async {
    final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw Exception('HTTP ${res.statusCode} loading playlist');
    }
    return parseImportedContent(name, res.body);
  }

  static List<String> _splitCsvLine(String line) {
    final out = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == ',' && !inQuotes) {
        out.add(buf.toString());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    out.add(buf.toString());
    return out;
  }
}
