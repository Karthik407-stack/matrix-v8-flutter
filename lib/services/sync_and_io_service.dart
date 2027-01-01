import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

/// Handles local persistence, MongoDB Atlas cloud sync, unlimited RFC-4180 CSV/TXT/HTTP/JSON
/// playlist import & export (with proper quoted-comma parsing), listening history, and error logs.
class SyncAndIoService {
  static const _kSettings = 'matrix_settings_v82';
  static const _kPlaylists = 'matrix_playlists_v82';
  static const _kLiked = 'matrix_liked_v82';
  static const _kAuth = 'matrix_auth_v82';
  static const _kLogs = 'matrix_logs_v82';
  static const _kHistory = 'matrix_history_v82';

  static Future<MatrixSettings> loadSettings() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kSettings);
    if (raw == null || raw.isEmpty) return MatrixSettings();
    try {
      return MatrixSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return MatrixSettings();
    }
  }

  static Future<void> saveSettings(MatrixSettings s) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kSettings, jsonEncode(s.toJson()));
  }

  static Future<List<PlaylistItem>> loadPlaylists() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kPlaylists);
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

  static Future<void> savePlaylists(List<PlaylistItem> playlists) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      _kPlaylists,
      jsonEncode(playlists.map((e) => e.toJson()).toList()),
    );
  }

  static Future<Set<String>> loadLikedIds() async {
    final p = await SharedPreferences.getInstance();
    return (p.getStringList(_kLiked) ?? []).toSet();
  }

  static Future<void> saveLikedIds(Set<String> ids) async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_kLiked, ids.toList());
  }

  static Future<List<Track>> loadHistory() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kHistory);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => Track.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveHistory(List<Track> items) async {
    final p = await SharedPreferences.getInstance();
    final trimmed = items.length > 100 ? items.sublist(0, 100) : items;
    await p.setString(_kHistory, jsonEncode(trimmed.map((e) => e.toJson()).toList()));
  }

  static Future<Map<String, String?>> loadAuth() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kAuth);
    if (raw == null || raw.isEmpty) return {'email': null, 'userId': null};
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return {'email': m['email']?.toString(), 'userId': m['userId']?.toString()};
    } catch (_) {
      return {'email': null, 'userId': null};
    }
  }

  static Future<void> saveAuth(String? email, String? userId) async {
    final p = await SharedPreferences.getInstance();
    if (email == null || userId == null) {
      await p.remove(_kAuth);
      return;
    }
    await p.setString(_kAuth, jsonEncode({'email': email, 'userId': userId}));
  }

  static Future<List<String>> loadLogs() async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(_kLogs) ?? [];
  }

  static Future<void> appendLog(String line) async {
    final p = await SharedPreferences.getInstance();
    final logs = p.getStringList(_kLogs) ?? [];
    final ts = DateTime.now().toIso8601String().substring(11, 19);
    logs.insert(0, '[$ts] $line');
    if (logs.length > 200) logs.removeRange(200, logs.length);
    await p.setStringList(_kLogs, logs);
  }

  static Future<void> clearLogs() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kLogs);
  }

  /// Synced email account sign-in/register with separate salted hashed Matrix password on Render/MongoDB.
  static Future<String> loginWithBackend({
    required String backendUrl,
    required String email,
    required String password,
    bool register = false,
  }) async {
    final cleanId = email.trim().toLowerCase();
    final cleanBase = backendUrl.trim().replaceAll(RegExp(r'/$'), '');
    final endpoint = register ? '/api/auth/register' : '/api/auth/login';
    final uri = Uri.parse('$cleanBase$endpoint');
    final res = await http
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          // Send identifier + email + username so any backend field name matches cleanly!
          body: jsonEncode({
            'identifier': cleanId,
            'email': cleanId,
            'username': cleanId.split('@').first,
            'password': password,
          }),
        )
        .timeout(const Duration(seconds: 65));

    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {}

    if (res.statusCode >= 400 || data['error'] != null) {
      throw Exception((data['error'] ?? 'Auth failed (HTTP ${res.statusCode})').toString());
    }
    final userObj = data['user'];
    final userId = (data['userId'] ??
            data['id'] ??
            (userObj is Map ? (userObj['id'] ?? userObj['_id'] ?? userObj['email']) : null) ??
            cleanId)
        .toString();
    await saveAuth(cleanId, userId);
    return userId;
  }

  static Future<void> syncToCloud({
    required String backendUrl,
    required String userId,
    required MatrixSettings settings,
    required List<PlaylistItem> playlists,
    required Set<String> likedIds,
  }) async {
    final cleanBase = backendUrl.trim().replaceAll(RegExp(r'/$'), '');
    final uri = Uri.parse('$cleanBase/api/sync');
    await http
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'userId': userId,
            'settings': settings.toJson(),
            'playlists': playlists.map((p) => p.toJson()).toList(),
            'likedIds': likedIds.toList(),
          }),
        )
        .timeout(const Duration(seconds: 15));
  }

  // ---- Proper RFC-4180 CSV parser (handles quoted commas like "Anirudh, Sid Sriram") ----
  static List<String> _splitCsvLine(String line) {
    final fields = <String>[];
    final buf = StringBuffer();
    bool inQuotes = false;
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
        fields.add(buf.toString().trim());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    fields.add(buf.toString().trim());
    return fields;
  }

  static Future<PlaylistItem> importFromHttpUrl(
    String name,
    String url, {
    bool skipDuplicates = true,
  }) async {
    final cleanedUrl = url.trim();
    final res = await http
        .get(
          Uri.parse(cleanedUrl),
          headers: const {'User-Agent': 'MatrixMusic/8.2'},
        )
        .timeout(const Duration(seconds: 25));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('HTTP ${res.statusCode} while fetching URL');
    }
    final decoded = utf8.decode(res.bodyBytes, allowMalformed: true);
    return parseImportedContent(name, decoded, skipDuplicates: skipDuplicates);
  }

  static PlaylistItem parseImportedContent(
    String name,
    String rawInput, {
    bool skipDuplicates = true,
  }) {
    // Strip UTF-8 BOM if present
    var raw = rawInput.replaceFirst('\uFEFF', '').trim();
    final tracks = <Track>[];
    final seenKeys = <String>{};

    void addUnique(Track t) {
      final key = '${t.title.toLowerCase().trim()}__${t.artist.toLowerCase().trim()}';
      if (t.title.trim().isEmpty) return;
      if (skipDuplicates && seenKeys.contains(key)) return;
      seenKeys.add(key);
      tracks.add(t);
    }

    if (raw.isEmpty) {
      return PlaylistItem(id: 'pl_${DateTime.now().millisecondsSinceEpoch}', name: name);
    }

    // 1. JSON array or object
    if (raw.startsWith('[') || raw.startsWith('{')) {
      try {
        final decoded = jsonDecode(raw);
        final list = decoded is List
            ? decoded
            : (decoded is Map ? (decoded['tracks'] ?? decoded['songs'] ?? decoded['items'] ?? []) : []);
        var i = 0;
        for (final item in (list as List)) {
          if (item is Map) {
            final m = Map<String, dynamic>.from(item);
            final title = (m['title'] ?? m['name'] ?? m['trackName'] ?? m['track'] ?? '').toString().trim();
            final artist = (m['artist'] ?? m['artists'] ?? m['artistName'] ?? 'Unknown Artist').toString().trim();
            final album = (m['album'] ?? m['albumName'] ?? 'Imported').toString().trim();
            final streamUrl = (m['streamUrl'] ?? m['url'] ?? m['audioUrl'])?.toString();
            final art = (m['artworkUrl'] ?? m['image'] ?? m['cover'])?.toString();
            final dur = int.tryParse('${m['durationSec'] ?? m['duration'] ?? 0}') ?? 0;
            addUnique(
              Track(
                id: 'imp_${DateTime.now().millisecondsSinceEpoch}_${i++}',
                title: title,
                artist: artist,
                album: album,
                durationSec: dur > 10000 ? dur ~/ 1000 : dur,
                artworkUrl: (art != null && art.startsWith('http')) ? art : null,
                streamUrl: (streamUrl != null && streamUrl.startsWith('http')) ? streamUrl : null,
                source: (streamUrl != null && streamUrl.startsWith('http')) ? 'http' : 'unmatched',
              ),
            );
          }
        }
        return PlaylistItem(
          id: 'pl_${DateTime.now().millisecondsSinceEpoch}',
          name: name,
          tracks: tracks,
        );
      } catch (_) {}
    }

    // 2. CSV (supports Spotify Exportify headers + generic CSV) or TXT ("Title - Artist")
    final lines = raw
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) {
      return PlaylistItem(id: 'pl_${DateTime.now().millisecondsSinceEpoch}', name: name);
    }

    final firstCols = _splitCsvLine(lines.first).map((c) => c.toLowerCase()).toList();
    final hasHeader = firstCols.any((c) =>
        c.contains('track name') ||
        c == 'title' ||
        c == 'song' ||
        c.contains('artist name') ||
        c == 'artist');

    int titleCol = 0;
    int artistCol = 1;
    int albumCol = 2;
    int durCol = -1;
    int urlCol = -1;
    int startRow = 0;

    if (hasHeader) {
      startRow = 1;
      titleCol = firstCols.indexWhere((c) => c.contains('track name') || c == 'title' || c == 'song' || c == 'name');
      artistCol = firstCols.indexWhere((c) => c.contains('artist'));
      albumCol = firstCols.indexWhere((c) => c.contains('album'));
      durCol = firstCols.indexWhere((c) => c.contains('duration'));
      urlCol = firstCols.indexWhere((c) => c.contains('stream') || c == 'url' || c.contains('audio'));
      if (titleCol < 0) titleCol = 0;
    }

    for (var i = startRow; i < lines.length; i++) {
      final line = lines[i];
      if (line.contains(',') && (hasHeader || _splitCsvLine(line).length >= 2)) {
        final cols = _splitCsvLine(line);
        final title = titleCol < cols.length ? cols[titleCol] : '';
        final artist = (artistCol >= 0 && artistCol < cols.length) ? cols[artistCol] : 'Unknown Artist';
        final album = (albumCol >= 0 && albumCol < cols.length) ? cols[albumCol] : 'Imported';
        var durSec = 0;
        if (durCol >= 0 && durCol < cols.length) {
          final parsed = int.tryParse(cols[durCol].replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
          durSec = parsed > 10000 ? parsed ~/ 1000 : parsed;
        }
        final url = (urlCol >= 0 && urlCol < cols.length && cols[urlCol].startsWith('http')) ? cols[urlCol] : null;
        addUnique(
          Track(
            id: 'imp_${DateTime.now().millisecondsSinceEpoch}_$i',
            title: title,
            artist: artist.replaceAll(';', ', '),
            album: album,
            durationSec: durSec,
            streamUrl: url,
            source: url != null ? 'http' : 'unmatched',
          ),
        );
      } else {
        // TXT format: "Title - Artist" or plain title
        final parts = line.split(RegExp(r'\s*[-–—|]\s*'));
        final title = parts.first.trim();
        final artist = parts.length > 1 ? parts.sublist(1).join(' - ').trim() : 'Unknown Artist';
        addUnique(
          Track(
            id: 'imp_${DateTime.now().millisecondsSinceEpoch}_$i',
            title: title,
            artist: artist,
            album: 'Imported',
            source: 'unmatched',
          ),
        );
      }
    }

    return PlaylistItem(
      id: 'pl_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      tracks: tracks,
    );
  }

  static String exportPlaylistCsv(PlaylistItem pl) {
    final buf = StringBuffer('Title,Artist,Album,DurationSec,Source,StreamUrl\n');
    String esc(String v) => '"${v.replaceAll('"', '""')}"';
    for (final t in pl.tracks) {
      buf.writeln('${esc(t.title)},${esc(t.artist)},${esc(t.album)},${t.durationSec},${esc(t.source)},${esc(t.streamUrl ?? '')}');
    }
    return buf.toString();
  }

  static String exportPlaylistTxt(PlaylistItem pl) =>
      pl.tracks.map((t) => '${t.title} - ${t.artist}').join('\n');

  static String exportPlaylistJson(PlaylistItem pl) =>
      const JsonEncoder.withIndent('  ').convert(pl.toJson());

  static Future<File> writeExportFile(String fileName, String content) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/$fileName');
    await f.writeAsString(content, encoding: utf8);
    return f;
  }
}
