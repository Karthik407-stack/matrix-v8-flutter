import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/models.dart';

/// Free, open, legal audio catalog powered by Audius Discovery API (no key required)
/// plus LRCLIB synced lyrics lookup.
class AudiusService {
  static const String _discovery = 'https://discoveryprovider.audius.co/v1';
  static const String _appName = 'MatrixMusicApp';

  static Future<List<Track>> searchTracks(String query, {int limit = 25}) async {
    if (query.trim().isEmpty) return [];
    final uri = Uri.parse(
      '$_discovery/tracks/search?query=${Uri.encodeQueryComponent(query)}&limit=$limit&app_name=$_appName',
    );
    final res = await http.get(uri).timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) {
      throw Exception('Audius search HTTP ${res.statusCode}');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final list = (data['data'] as List?) ?? [];
    return list.map((raw) => _mapTrack(raw as Map<String, dynamic>)).toList();
  }

  static Future<List<Track>> getTrending({int limit = 25, String genre = ''}) async {
    final g = genre.isNotEmpty ? '&genre=${Uri.encodeQueryComponent(genre)}' : '';
    final uri = Uri.parse('$_discovery/tracks/trending?limit=$limit$g&app_name=$_appName');
    final res = await http.get(uri).timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) {
      throw Exception('Audius trending HTTP ${res.statusCode}');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final list = (data['data'] as List?) ?? [];
    return list.map((raw) => _mapTrack(raw as Map<String, dynamic>)).toList();
  }

  static String streamUrlFor(String trackId) {
    return '$_discovery/tracks/${Uri.encodeComponent(trackId)}/stream?app_name=$_appName';
  }

  static Track _mapTrack(Map<String, dynamic> j) {
    final id = (j['id'] ?? '').toString();
    final user = (j['user'] as Map<String, dynamic>?) ?? {};
    final artwork = (j['artwork'] as Map<String, dynamic>?) ?? {};
    final artUrl = (artwork['480x480'] ?? artwork['1000x1000'] ?? artwork['150x150'])?.toString();
    final genre = (j['genre'] ?? 'Music').toString();
    return Track(
      id: 'aud_$id',
      title: (j['title'] ?? 'Untitled').toString(),
      artist: (user['name'] ?? 'Unknown Artist').toString(),
      album: genre,
      composer: (user['handle'] ?? '').toString(),
      language: 'All',
      year: DateTime.tryParse('${j['release_date'] ?? ''}')?.year ?? 2026,
      durationSec: int.tryParse('${j['duration'] ?? 0}') ?? 0,
      playCount: int.tryParse('${j['play_count'] ?? 0}') ?? 0,
      artworkUrl: artUrl,
      streamUrl: streamUrlFor(id),
      source: 'audius',
    );
  }

  static Future<String?> fetchLyrics(String title, String artist) async {
    try {
      final uri = Uri.parse(
        'https://lrclib.net/api/get?track_name=${Uri.encodeQueryComponent(title)}&artist_name=${Uri.encodeQueryComponent(artist)}',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      return (data['syncedLyrics'] ?? data['plainLyrics'])?.toString();
    } catch (_) {
      return null;
    }
  }
}
