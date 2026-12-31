import 'dart:math';
import '../models/models.dart';

/// Implements Matrix v8.0's 3 exact queue rules:
/// 1. Album -> finish all tracks in album, then move automatically to next album.
/// 2. Playlist (200-300+ songs) -> stay strictly inside playlist (normal or Shuffle, zero repeats)
///    until every song in that playlist has played; ONLY THEN trigger autoplay/other songs.
/// 3. Jump-to-song (A, B, C, D lined up -> user taps Z):
///    Z plays immediately AND A, B, C, D are preserved right behind Z in the upcoming queue.
class QueueManager {
  PlaybackContextType contextType = PlaybackContextType.radio;
  String contextLabel = 'Queue';
  String? currentAlbumId;
  bool playlistLocked = false;

  Track? currentTrack;
  final List<Track> upcoming = [];
  final List<Track> history = [];
  final Set<String> playedInContext = {};
  final Random _rng = Random();

  /// Start playing an album in order.
  void startAlbum(AlbumItem album, {int startIndex = 0, bool shuffle = false}) {
    if (album.tracks.isEmpty) return;
    contextType = PlaybackContextType.album;
    contextLabel = album.title;
    currentAlbumId = album.id;
    playlistLocked = false;
    playedInContext.clear();

    final list = List<Track>.from(album.tracks);
    if (shuffle) {
      final first = list.removeAt(startIndex.clamp(0, list.length - 1));
      list.shuffle(_rng);
      currentTrack = first;
      upcoming
        ..clear()
        ..addAll(list);
    } else {
      currentTrack = list[startIndex.clamp(0, list.length - 1)];
      upcoming
        ..clear()
        ..addAll(list.sublist((startIndex + 1).clamp(0, list.length)));
    }
    playedInContext.add(currentTrack!.id);
  }

  /// Start playing a playlist (200-300+ songs) strictly locked until all songs finish.
  void startPlaylist(PlaylistItem playlist, {int startIndex = 0, bool shuffle = false}) {
    if (playlist.tracks.isEmpty) return;
    contextType = PlaybackContextType.playlist;
    contextLabel = playlist.name;
    currentAlbumId = null;
    playlistLocked = true;
    playedInContext.clear();

    final list = List<Track>.from(playlist.tracks);
    final idx = startIndex.clamp(0, list.length - 1);
    final chosen = list.removeAt(idx);
    if (shuffle) {
      list.shuffle(_rng);
    }
    currentTrack = chosen;
    upcoming
      ..clear()
      ..addAll(list);
    playedInContext.add(chosen.id);
  }

  /// Rule 3: User is playing A (with B, C, D lined up) and taps a new song Z.
  /// Z plays IMMEDIATELY, and [A, B, C, D] are preserved right behind Z in the queue!
  void jumpToSongPreservingQueue(Track newSongZ) {
    final preserved = <Track>[];
    if (currentTrack != null && currentTrack!.id != newSongZ.id) {
      preserved.add(currentTrack!);
    }
    for (final t in upcoming) {
      if (t.id != newSongZ.id) {
        preserved.add(t);
      }
    }
    currentTrack = newSongZ;
    upcoming
      ..clear()
      ..addAll(preserved);
  }

  /// Advance to the next track honoring Rules 1 & 2.
  /// Returns null only if nothing is left anywhere.
  Track? advance({
    required bool repeatOne,
    required bool repeatAll,
    required bool autoNextAlbum,
    required bool autoplayAfterPlaylist,
    required List<AlbumItem> allAlbums,
    required List<Track> autoplayPool,
  }) {
    if (repeatOne && currentTrack != null) {
      return currentTrack;
    }

    if (currentTrack != null) {
      history.insert(0, currentTrack!);
      if (history.length > 200) history.removeLast();
    }

    // Still songs left in the current queue (album, locked playlist, or preserved A,B,C,D)
    if (upcoming.isNotEmpty) {
      final next = upcoming.removeAt(0);
      currentTrack = next;
      playedInContext.add(next.id);
      return next;
    }

    // Rule 1: Album finished -> automatically load next album!
    if (contextType == PlaybackContextType.album && autoNextAlbum && allAlbums.isNotEmpty) {
      final curIdx = allAlbums.indexWhere((a) => a.id == currentAlbumId);
      final nextAlbum = allAlbums[(curIdx + 1) % allAlbums.length];
      if (nextAlbum.tracks.isNotEmpty) {
        startAlbum(nextAlbum, startIndex: 0);
        return currentTrack;
      }
    }

    // Rule 2: Playlist finished all 200-300+ songs -> NOW allow autoplay/other songs
    if (contextType == PlaybackContextType.playlist) {
      playlistLocked = false;
      if (repeatAll && history.isNotEmpty) {
        // Optional explicit repeat-all override
        final restored = history.reversed.toList();
        history.clear();
        currentTrack = restored.removeAt(0);
        upcoming
          ..clear()
          ..addAll(restored);
        return currentTrack;
      }
      if (autoplayAfterPlaylist && autoplayPool.isNotEmpty) {
        final candidates = autoplayPool
            .where((t) => !playedInContext.contains(t.id))
            .toList();
        final next = (candidates.isNotEmpty ? candidates : autoplayPool).first;
        contextType = PlaybackContextType.radio;
        contextLabel = 'Autoplay Radio';
        currentTrack = next;
        upcoming
          ..clear()
          ..addAll((candidates.isNotEmpty ? candidates : autoplayPool).skip(1).take(25));
        return next;
      }
    }

    // Generic radio autoplay
    if (autoplayPool.isNotEmpty) {
      final next = autoplayPool.firstWhere(
        (t) => t.id != currentTrack?.id,
        orElse: () => autoplayPool.first,
      );
      currentTrack = next;
      return next;
    }

    currentTrack = null;
    return null;
  }

  Track? previous() {
    if (history.isEmpty) return currentTrack;
    if (currentTrack != null) {
      upcoming.insert(0, currentTrack!);
    }
    final prev = history.removeAt(0);
    currentTrack = prev;
    return prev;
  }

  void addNext(Track track) {
    upcoming.insert(0, track);
  }

  void addToEnd(Track track) {
    upcoming.add(track);
  }

  void reorderUpcoming(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex -= 1;
    final item = upcoming.removeAt(oldIndex);
    upcoming.insert(newIndex, item);
  }

  void removeUpcomingAt(int index) {
    if (index >= 0 && index < upcoming.length) {
      upcoming.removeAt(index);
    }
  }
}
