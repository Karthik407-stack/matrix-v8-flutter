import 'package:jiosaavn/src/jiosaavn.dart';
import '../models/models.dart';

/// Primary online music catalog powered by JioSaavn (free, ad-free direct streams,
/// full albums, movie soundtracks, multi-language Telugu/Tamil/Hindi/Malayalam/Kannada/English).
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

  static List<String> _qualityOrder(String preferred) {
    switch (preferred) {
      case '96kbps':
        return const ['96kbps', '160kbps', '320kbps', '48kbps'];
      case '160kbps':
        return const ['160kbps', '320kbps', '96kbps', '48kbps'];
      default:
        return const ['320kbps', '160kbps', '96kbps', '48kbps'];
    }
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

  static String _cap(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1).toLowerCase();
  }

  static Track? _mapSong(
    dynamic raw, {
    String fallbackLanguage = 'Telugu',
    String preferredQuality = '320kbps',
  }) {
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
        preferred: _qualityOrder(preferredQuality),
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
        if (l.isNotEmpty) lang = _cap(l);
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

  static Future<List<Track>> searchTracks(
    String query, {
    String language = 'Telugu',
    String preferredQuality = '320kbps',
  }) async {
    if (query.trim().isEmpty) return [];
    final res = await _client.search.songs(query.trim());
    final tracks = <Track>[];
    for (final raw in res.results) {
      final t = _mapSong(
        raw,
        fallbackLanguage: language,
        preferredQuality: preferredQuality,
      );
      if (t != null) tracks.add(t);
    }
    return tracks;
  }

  /// Searches real movie/music albums (so searching a movie name returns the full album).
  static Future<List<AlbumItem>> searchAlbums(
    String query, {
    String fallbackLanguage = 'Telugu',
  }) async {
    if (query.trim().isEmpty) return [];
    final res = await _client.search.albums(query.trim());
    final albums = <AlbumItem>[];
    for (final raw in res.results) {
      try {
        final d = raw as dynamic;
        final id = (d.id ?? '').toString();
        if (id.isEmpty) continue;
        final title = _unescape((d.name ?? 'Album').toString());
        final art = _pickBestLink(d.image, preferred: const ['500x500', '150x150', '50x50']);
        int year = 2026;
        try {
          year = int.tryParse('${d.year ?? 2026}') ?? 2026;
        } catch (_) {}
        String lang = fallbackLanguage;
        try {
          final l = d.language?.toString() ?? '';
          if (l.isNotEmpty) lang = _cap(l);
        } catch (_) {}
        String artistLine = '';
        try {
          if (d.primaryArtists is List) {
            artistLine = (d.primaryArtists as List)
                .map((e) => (e is Map ? e['name'] : (e as dynamic).name)?.toString() ?? '')
                .where((s) => s.isNotEmpty)
                .join(' • ');
          } else {
            artistLine = _unescape((d.primaryArtists ?? '').toString());
          }
        } catch (_) {}
        albums.add(
          AlbumItem(
            id: id,
            title: title,
            type: 'Album',
            language: lang,
            year: year,
            creditsLine: artistLine.isEmpty ? lang : artistLine,
            artworkUrl: art,
            tracks: const [],
          ),
        );
      } catch (_) {}
    }
    return albums;
  }

  /// Loads every song belonging to an album by its JioSaavn album ID.
  static Future<AlbumItem?> getAlbumDetails(
    String albumId, {
    AlbumItem? fallback,
    String preferredQuality = '320kbps',
  }) async {
    try {
      dynamic raw;
      try {
        raw = await (_client as dynamic).albums.detailsById(albumId);
      } catch (_) {
        try {
          raw = await (_client as dynamic).album.detailsById(albumId);
        } catch (_) {
          raw = null;
        }
      }
      if (raw == null && fallback != null && fallback.title.isNotEmpty) {
        final byName = await searchTracks(
          fallback.title,
          language: fallback.language,
          preferredQuality: preferredQuality,
        );
        final target = fallback.title.toLowerCase().trim();
        final matched = byName
            .where((t) =>
                t.album.toLowerCase().contains(target) ||
                target.contains(t.album.toLowerCase()))
            .toList();
        final finalTracks = matched.isNotEmpty ? matched : byName;
        return AlbumItem(
          id: albumId,
          title: fallback.title,
          type: finalTracks.length <= 2 ? 'Single' : (finalTracks.length <= 5 ? 'EP' : 'Album'),
          language: fallback.language,
          year: fallback.year,
          creditsLine: fallback.creditsLine.isNotEmpty
              ? fallback.creditsLine
              : finalTracks.take(3).map((t) => t.artist).toSet().join(' • '),
          artworkUrl: fallback.artworkUrl ?? (finalTracks.isNotEmpty ? finalTracks.first.artworkUrl : null),
          tracks: finalTracks,
        );
      }
      if (raw == null) return fallback;
      final d = raw as dynamic;
      final songsList = (d.songs as List?) ?? [];
      final tracks = <Track>[];
      for (final s in songsList) {
        final t = _mapSong(
          s,
          fallbackLanguage: fallback?.language ?? 'Telugu',
          preferredQuality: preferredQuality,
        );
        if (t != null) tracks.add(t);
      }
      if (tracks.isEmpty && fallback != null) return fallback;
      final title = _unescape((d.name ?? fallback?.title ?? 'Album').toString());
      final art = _pickBestLink(d.image, preferred: const ['500x500', '150x150', '50x50']) ?? fallback?.artworkUrl;
      int year = fallback?.year ?? 2026;
      try {
        year = int.tryParse('${d.year ?? year}') ?? year;
      } catch (_) {}
      String lang = fallback?.language ?? 'Telugu';
      try {
        final l = d.language?.toString() ?? '';
        if (l.isNotEmpty) lang = _cap(l);
      } catch (_) {}
      return AlbumItem(
        id: albumId,
        title: title,
        type: tracks.length <= 2 ? 'Single' : (tracks.length <= 5 ? 'EP' : 'Album'),
        language: lang,
        year: year,
        creditsLine: fallback?.creditsLine ?? tracks.take(3).map((t) => t.artist).toSet().join(' • '),
        artworkUrl: art,
        tracks: tracks,
      );
    } catch (_) {
      return fallback;
    }
  }

  static bool _isJunkTitle(String title) {
    final l = title.toLowerCase();
    const junk = [
      'karaoke',
      'lo-fi',
      'lofi',
      'slowed',
      'reverb',
      '8d',
      'ringtone',
      'dialogue',
      'mashup',
      'status',
      'whatsapp',
      'cover version',
      'instrumental version',
      'bgm mix',
    ];
    return junk.any(l.contains);
  }

  /// Fetches REAL official movie/music albums matching selected languages × artists/directors
  /// (filtering out karaoke/lo-fi/cover/status junk).
  static Future<List<AlbumItem>> getPersonalizedAlbums({
    required List<String> languages,
    required List<String> artists,
    String sortOrder = 'newest',
  }) async {
    final safeLangs = languages.isEmpty ? ['Telugu'] : languages;
    final allowedLower = safeLangs.map((l) => l.toLowerCase()).toSet();
    final seenIds = <String>{};
    final out = <AlbumItem>[];

    Future<void> runAlbumQuery(String q, String fallbackLang) async {
      try {
        final hits = await searchAlbums(q, fallbackLanguage: fallbackLang);
        for (final alb in hits) {
          if (seenIds.contains(alb.id)) continue;
          if (_isJunkTitle(alb.title)) continue;
          final aLang = alb.language.toLowerCase();
          if (allowedLower.isNotEmpty &&
              !allowedLower.contains('all') &&
              !allowedLower.contains(aLang)) {
            continue;
          }
          seenIds.add(alb.id);
          out.add(alb);
        }
      } catch (_) {}
    }

    if (artists.isNotEmpty) {
      final futures = <Future<void>>[];
      for (final artist in artists.take(6)) {
        for (final lang in safeLangs.take(3)) {
          futures.add(runAlbumQuery('$artist $lang', lang));
        }
      }
      await Future.wait(futures);
    } else {
      final futures = safeLangs
          .take(4)
          .map((lang) => runAlbumQuery('$lang movie 2025 2026', lang))
          .toList();
      await Future.wait(futures);
    }

    if (sortOrder == 'oldest') {
      out.sort((a, b) => a.year.compareTo(b.year));
    } else {
      out.sort((a, b) => b.year.compareTo(a.year));
    }
    return out;
  }

  /// Fetches personalized Home tracks matching ALL selected languages × ALL selected artists/directors,
  /// filtering out covers/karaoke/lo-fi junk and sorting newest → oldest.
  static Future<List<Track>> getPersonalizedFeed({
    required List<String> languages,
    required List<String> artists,
    String sortOrder = 'newest',
    String preferredQuality = '320kbps',
  }) async {
    final safeLangs = languages.isEmpty ? ['Telugu'] : languages;
    final allowedLower = safeLangs.map((l) => l.toLowerCase()).toSet();
    final seenIds = <String>{};
    final out = <Track>[];

    Future<void> runQuery(String q, String fallbackLang) async {
      try {
        final hits = await searchTracks(
          q,
          language: fallbackLang,
          preferredQuality: preferredQuality,
        );
        for (final t in hits) {
          if (seenIds.contains(t.id)) continue;
          if (_isJunkTitle(t.title) || _isJunkTitle(t.album)) continue;
          if (t.durationSec > 0 && t.durationSec < 90) continue; // skip short teasers/ringtones
          final tLang = t.language.toLowerCase();
          if (allowedLower.isNotEmpty &&
              !allowedLower.contains('all') &&
              !allowedLower.contains(tLang)) {
            continue;
          }
          seenIds.add(t.id);
          out.add(t);
        }
      } catch (_) {}
    }

    if (artists.isNotEmpty) {
      final limitedArtists = artists.take(6).toList();
      final futures = <Future<void>>[];
      for (final artist in limitedArtists) {
        for (final lang in safeLangs.take(3)) {
          futures.add(runQuery('$artist $lang movie songs', lang));
        }
      }
      await Future.wait(futures);
    } else {
      final futures = safeLangs
          .take(4)
          .map((lang) => runQuery('$lang superhit movie songs', lang))
          .toList();
      await Future.wait(futures);
    }

    if (sortOrder == 'popular') {
      out.sort((a, b) => b.playCount.compareTo(a.playCount));
    } else if (sortOrder == 'oldest') {
      out.sort((a, b) => a.year.compareTo(b.year));
    } else {
      out.sort((a, b) {
        final y = b.year.compareTo(a.year);
        if (y != 0) return y;
        return b.playCount.compareTo(a.playCount);
      });
    }
    return out;
  }

  static String cleanSearchTitle(String raw) {
    return raw
        .replaceAll(RegExp(r'\(from\s+[^)]*\)', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[from\s+[^\]]*\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\(feat\.?[^)]*\)', caseSensitive: false), '')
        .replaceAll(RegExp(r'\(ft\.?[^)]*\)', caseSensitive: false), '')
        .replaceAll(RegExp(r'\(with\s+[^)]*\)', caseSensitive: false), '')
        .replaceAll(RegExp(r'-\s*(from|remastered|original motion picture|soundtrack|official|lyric|audio|video).*', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Auto-matches an imported track with smart title cleaning, fallback queries, and retries.
  static Future<Track?> matchImportedTrack(
    Track seed, {
    String preferredQuality = '160kbps',
    int maxRetries = 2,
  }) async {
    final cTitle = cleanSearchTitle(seed.title);
    final firstArtist = seed.artist.split(RegExp(r'[,&;/]')).first.trim();
    final queries = <String>[
      if (cTitle.isNotEmpty && firstArtist.isNotEmpty && firstArtist.toLowerCase() != 'unknown artist')
        '$cTitle $firstArtist',
      if (cTitle.isNotEmpty) cTitle,
      if (seed.title.trim().isNotEmpty && seed.title.trim() != cTitle) seed.title.trim(),
    ];
    if (queries.isEmpty) return null;

    for (var attempt = 0; attempt <= maxRetries.clamp(0, 3); attempt++) {
      for (final q in queries) {
        try {
          final hits = await searchTracks(
            q,
            language: seed.language,
            preferredQuality: preferredQuality,
          );
          if (hits.isNotEmpty) {
            final best = hits.first;
            return best.copyWith(
              id: seed.id.isNotEmpty ? seed.id : best.id,
              album: best.album.isNotEmpty ? best.album : seed.album,
            );
          }
        } catch (_) {}
      }
      if (attempt < maxRetries) {
        await Future.delayed(Duration(milliseconds: 280 * (attempt + 1)));
      }
    }
    return null;
  }
}
