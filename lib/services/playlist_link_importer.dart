import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/models.dart';

/// Extracts track titles & artists from PUBLIC Spotify and YouTube / YouTube Music
/// playlist URLs directly on-device (no API key or Render server needed).
/// Matrix then auto-matches every extracted track on JioSaavn in the background.
class PlaylistLinkImporter {
  static bool isSpotifyPlaylistUrl(String url) =>
      url.contains('open.spotify.com/playlist/') || url.contains('spotify:playlist:');

  static bool isYouTubePlaylistUrl(String url) =>
      (url.contains('youtube.com/') || url.contains('youtu.be/')) && url.contains('list=');

  static String? _extractSpotifyId(String url) {
    final m = RegExp(r'playlist[:/]([A-Za-z0-9]+)').firstMatch(url);
    return m?.group(1);
  }

  static String? _extractYouTubeListId(String url) {
    final m = RegExp(r'[?&]list=([A-Za-z0-9_-]+)').firstMatch(url);
    return m?.group(1);
  }

  static String _cleanHtml(String s) {
    return s
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&#x27;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .trim();
  }

  static Future<PlaylistItem> importFromSpotify(
    String name,
    String url, {
    bool skipDuplicates = true,
  }) async {
    final id = _extractSpotifyId(url.trim());
    if (id == null || id.isEmpty) {
      throw Exception('Invalid Spotify playlist link.');
    }

    final embedUri = Uri.parse('https://open.spotify.com/embed/playlist/$id');
    final res = await http.get(
      embedUri,
      headers: const {
        'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/126.0 Mobile Safari/537.36',
        'Accept-Language': 'en-US,en;q=0.9',
      },
    ).timeout(const Duration(seconds: 25));

    if (res.statusCode != 200) {
      throw Exception('Could not load Spotify playlist (HTTP ${res.statusCode}). Make sure it is set to Public.');
    }

    final body = utf8.decode(res.bodyBytes, allowMalformed: true);
    final tracks = <Track>[];
    final seen = <String>{};
    String resolvedName = name.trim();

    // Parse __NEXT_DATA__ JSON inside Spotify's public embed page
    final nextDataMatch = RegExp(
      r'<script id="__NEXT_DATA__"[^>]*>(.*?)</script>',
      dotAll: true,
    ).firstMatch(body);

    if (nextDataMatch != null) {
      try {
        final data = jsonDecode(nextDataMatch.group(1)!) as Map<String, dynamic>;
        final entity = (((data['props'] as Map?)?['pageProps'] as Map?)?['state'] as Map?)?['data'];
        final entityMap = (entity is Map) ? (entity['entity'] as Map?) : null;
        if (entityMap != null) {
          final eTitle = entityMap['name']?.toString().trim() ?? '';
          if (eTitle.isNotEmpty && (resolvedName.isEmpty || resolvedName == 'Imported Playlist')) {
            resolvedName = _cleanHtml(eTitle);
          }
          final trackList = (entityMap['trackList'] as List?) ?? [];
          for (var i = 0; i < trackList.length; i++) {
            final item = trackList[i];
            if (item is! Map) continue;
            final title = _cleanHtml((item['title'] ?? '').toString());
            final subtitle = _cleanHtml((item['subtitle'] ?? 'Unknown Artist').toString());
            if (title.isEmpty) continue;
            final key = '${title.toLowerCase()}__${subtitle.toLowerCase()}';
            if (skipDuplicates && seen.contains(key)) continue;
            seen.add(key);
            final durMs = int.tryParse('${item['duration'] ?? 0}') ?? 0;
            tracks.add(
              Track(
                id: 'sp_${id}_$i',
                title: title,
                artist: subtitle.replaceAll('\u00A0', ' '),
                album: resolvedName.isEmpty ? 'Spotify Import' : resolvedName,
                durationSec: durMs > 0 ? durMs ~/ 1000 : 0,
                source: 'unmatched',
              ),
            );
          }
        }
      } catch (_) {}
    }

    if (tracks.isEmpty) {
      throw Exception(
        'No tracks found. Make sure the Spotify playlist is Public (or export CSV and import that for 300+ songs).',
      );
    }

    return PlaylistItem(
      id: 'pl_${DateTime.now().millisecondsSinceEpoch}',
      name: resolvedName.isEmpty ? 'Spotify Playlist' : resolvedName,
      tracks: tracks,
    );
  }

  static Future<PlaylistItem> importFromYouTube(
    String name,
    String url, {
    bool skipDuplicates = true,
  }) async {
    final listId = _extractYouTubeListId(url.trim());
    if (listId == null || listId.isEmpty) {
      throw Exception('Invalid YouTube / YouTube Music playlist link.');
    }

    final uri = Uri.parse('https://www.youtube.com/playlist?list=$listId');
    final res = await http.get(
      uri,
      headers: const {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/126.0 Safari/537.36',
        'Accept-Language': 'en-US,en;q=0.9',
      },
    ).timeout(const Duration(seconds: 25));

    if (res.statusCode != 200) {
      throw Exception('Could not load YouTube playlist (HTTP ${res.statusCode}). Make sure it is Public.');
    }

    final body = utf8.decode(res.bodyBytes, allowMalformed: true);
    final tracks = <Track>[];
    final seen = <String>{};
    String resolvedName = name.trim();

    final initMatch = RegExp(r'var ytInitialData = (\{.*?\});</script>', dotAll: true).firstMatch(body);
    if (initMatch != null) {
      try {
        final rawJson = initMatch.group(1)!;
        // Walk all "playlistVideoRenderer" objects safely via regex extraction of title + shortBylineText
        final decoded = jsonDecode(rawJson);
        void walk(dynamic node) {
          if (node is Map) {
            if (node.containsKey('playlistVideoRenderer') && node['playlistVideoRenderer'] is Map) {
              final v = node['playlistVideoRenderer'] as Map;
              String title = '';
              final tObj = v['title'];
              if (tObj is Map) {
                if (tObj['runs'] is List && (tObj['runs'] as List).isNotEmpty) {
                  title = ((tObj['runs'] as List).first['text'] ?? '').toString();
                } else if (tObj['simpleText'] != null) {
                  title = tObj['simpleText'].toString();
                }
              }
              String artist = 'Unknown Artist';
              final aObj = v['shortBylineText'];
              if (aObj is Map && aObj['runs'] is List && (aObj['runs'] as List).isNotEmpty) {
                artist = ((aObj['runs'] as List).first['text'] ?? 'Unknown Artist').toString();
              }
              title = _cleanHtml(title)
                  .replaceAll(RegExp(r'\s*[\(\[]?(official|lyric|video|audio|full song|hd|4k|mv)[\s\w]*[\)\]]?', caseSensitive: false), '')
                  .trim();
              artist = _cleanHtml(artist).replaceAll(' - Topic', '').trim();
              if (title.isNotEmpty) {
                // Split "Song - Artist" if artist is generic
                if (title.contains(' - ')) {
                  final parts = title.split(' - ');
                  if (parts.length >= 2) {
                    title = parts[0].trim();
                    if (artist == 'Unknown Artist' || artist.length > 35) {
                      artist = parts[1].trim();
                    }
                  }
                }
                final key = '${title.toLowerCase()}__${artist.toLowerCase()}';
                if (!skipDuplicates || seen.add(key)) {
                  tracks.add(
                    Track(
                      id: 'yt_${listId}_${tracks.length}',
                      title: title,
                      artist: artist,
                      album: resolvedName.isEmpty ? 'YouTube Import' : resolvedName,
                      source: 'unmatched',
                    ),
                  );
                }
              }
              return;
            }
            if (node.containsKey('playlistMetadataRenderer') && node['playlistMetadataRenderer'] is Map) {
              final pt = (node['playlistMetadataRenderer'] as Map)['title']?.toString() ?? '';
              if (pt.isNotEmpty && (resolvedName.isEmpty || resolvedName == 'Imported Playlist')) {
                resolvedName = _cleanHtml(pt);
              }
            }
            for (final val in node.values) {
              walk(val);
            }
          } else if (node is List) {
            for (final e in node) {
              walk(e);
            }
          }
        }
        walk(decoded);
      } catch (_) {}
    }

    if (tracks.isEmpty) {
      throw Exception(
        'No tracks extracted. Make sure the playlist is Public/Unlisted (or use CSV/TXT import for unlimited songs).',
      );
    }

    return PlaylistItem(
      id: 'pl_${DateTime.now().millisecondsSinceEpoch}',
      name: resolvedName.isEmpty ? 'YouTube Playlist' : resolvedName,
      tracks: tracks,
    );
  }
}
