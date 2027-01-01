import 'package:jiosaavn/src/jiosaavn.dart';
import '../models/models.dart';

/// Primary online music catalog powered by JioSaavn (free, ad-free direct streams,
/// full Telugu / Hindi / Tamil / Malayalam / Kannada / English movie soundtracks).
/// Runs directly on-device — no Render proxy server or bot-checks.
class JioSaavnService {
  static final JioSaavnClient _client = JioSaavnClient();

  static String _unescape(String s) {
    return s
        .replaceAll('&quot;', '"')
        .replaceAll('&#039;', "'")
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .trim();
  }

  static String? _pickBestLink(dynamic items, {List<String> preferred = const []}) {
    if (items is! List || items.isEmpty) return null;
    for (final q in preferred) {
      for (final e in items) {
        try {
          final quality = ((e as dynamic).quality ?? '').toString().toLowerCase();
          final link = ((e as dynamic).link ?? '').toString();
          if (quality.contains(q.toLowerCase()) && link.startsWith('http')) {
            return link;
          }
        } catch (_) {}
      }
    }
    try {
      final last = items.last as dynamic;
      final link = (last.link ?? '').toString();
      if (link.startsWith('http')) return link;
    } catch (_) {}
    return null;
  }

  static Track? _mapSong(dynamic raw, {String fallbackLanguage = 'Telugu'}) {
    try {
      final id = (raw.id ?? '').toString();
      if (id.isEmpty) return null;

      final title = _unescape((raw.name ?? 'Untitled').toString());
      final artist = _unescape((raw.primaryArtists ?? 'Unknown Artist').toString());
      String albumName = 'Single';
      try {
        final aName = raw.album?.name?.toString() ?? '';
        if (aName.isNotEmpty) albumName = _unescape(aName);
      } catch (_) {}

      final streamUrl = _pickBestLink(
        raw.downloadUrl,
        preferred: const ['320kbps', '160kbps', '96kbps', '48kbps'],
      );
      if (streamUrl == null) return null;

      final artworkUrl = _pickBestLink(
        raw.image,
        preferred: const ['500x500', '150x150', '50x50'],
      );

      int durationSec = 0;
      try {
        durationSec = int.tryParse('${raw.duration ?? 0}') ?? 0;
      } catch (_) {}

      int playCount = 0;
      try {
        playCount = int.tryParse('${raw.playCount ?? 0}') ?? 0;
      } catch (_) {}

      int year = 2026;
      try {
        year = int.tryParse('${raw.year ?? 2026}') ?? 2026;
      } catch (_) {}

      String lang = fallbackLanguage;
      try {
        final l = raw.language?.toString() ?? '';
        if (l.isNotEmpty) lang = l[0].toUpperCase() + l.substring(1);
      } catch (_) {}

      return Track(
        id: 'js_$id',
        title: title,
        artist: artist,
        album: albumName,
        language: lang,
        year: year,
        durationSec: durationSec,
        playCount: playCount,
        artworkUrl: artworkUrl,
        streamUrl: streamUrl,
        source: 'jiosaavn',
      );
    } catch (_) {
      return null;
    }
  }

  static Future<List<Track>> searchTracks(String query, {String language = 'Telugu'}) async {
    if (query.trim().isEmpty) return [];
    final res = await _client.search.songs(query.trim());
    final tracks = <Track>[];
    for (final raw in res.results) {
      final t = _mapSong(raw, fallbackLanguage: language);
      if (t != null) tracks.add(t);
    }
    return tracks;
  }

  static Future<List<Track>> getTrendingByLanguage(String language) async {
    final seedQuery = switch (language.toLowerCase()) {
      'hindi' => 'latest hindi hits 2026',
      'tamil' => 'latest tamil hits 2026',
      'malayalam' => 'latest malayalam hits 2026',
      'kannada' => 'latest kannada hits 2026',
      'english' => 'top english hits 2026',
      'all' => 'trending indian hits 2026',
      _ => 'latest telugu hits 2026',
    };
    return searchTracks(seedQuery, language: language);
  }
}
