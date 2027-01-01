import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/models.dart';

/// Requests Android audio permission and automatically scans local MP3/M4A/FLAC/WAV/OGG
/// files into the built-in "LOCAL AUDIO" folder without blocking playback or UI.
class LocalScannerService {
  static Future<bool> requestAudioPermission() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      // Android 13+ uses READ_MEDIA_AUDIO (Permission.audio)
      final audioStatus = await Permission.audio.request();
      if (audioStatus.isGranted) return true;

      // Older Android (<= 12) falls back to READ_EXTERNAL_STORAGE
      final storageStatus = await Permission.storage.request();
      return storageStatus.isGranted;
    } catch (_) {
      return false;
    }
  }

  static Future<List<Track>> scanLocalAudio(MatrixSettings settings) async {
    if (kIsWeb || !Platform.isAndroid) return [];
    final allowedExt = <String>{
      if (settings.scanMp3) 'mp3',
      if (settings.scanM4a) 'm4a',
      if (settings.scanFlac) 'flac',
      if (settings.scanWav) 'wav',
      if (settings.scanOgg) 'ogg',
    };
    if (allowedExt.isEmpty) return [];

    // Minimum file size heuristic to skip tiny WhatsApp/notification sounds
    final minBytes = settings.minLocalDurationSec <= 0
        ? 0
        : settings.minLocalDurationSec * 12000; // ~96kbps heuristic

    const roots = [
      '/storage/emulated/0/Music',
      '/storage/emulated/0/Download',
      '/storage/emulated/0/Downloads',
      '/storage/emulated/0/Audio',
      '/storage/emulated/0/Documents',
      '/storage/emulated/0/Podcasts',
      '/storage/emulated/0/Ringtones',
    ];

    final seenPaths = <String>{};
    final found = <Track>[];

    for (final rootPath in roots) {
      final dir = Directory(rootPath);
      if (!await dir.exists()) continue;
      try {
        await for (final entity in dir.list(recursive: true, followLinks: false)) {
          if (entity is! File) continue;
          final path = entity.path;
          if (seenPaths.contains(path)) continue;
          final dot = path.lastIndexOf('.');
          if (dot < 0) continue;
          final ext = path.substring(dot + 1).toLowerCase();
          if (!allowedExt.contains(ext)) continue;

          // Ignore hidden/cache folders
          if (path.contains('/.')) continue;

          int size = 0;
          try {
            size = await entity.length();
          } catch (_) {
            continue;
          }
          if (size < minBytes) continue;

          seenPaths.add(path);
          final fileName = path.split('/').last;
          final cleanTitle = fileName
              .substring(0, fileName.lastIndexOf('.'))
              .replaceAll('_', ' ')
              .trim();

          final parentFolder = path.split('/').length >= 2
              ? path.split('/')[path.split('/').length - 2]
              : 'LOCAL AUDIO';

          found.add(
            Track(
              id: 'loc_${path.hashCode.abs()}',
              title: cleanTitle.isEmpty ? fileName : cleanTitle,
              artist: 'Local Device',
              album: parentFolder,
              language: 'Local',
              localPath: path,
              source: 'local',
            ),
          );
        }
      } catch (_) {
        // Safely skip restricted directories on scoped storage
      }
    }

    found.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return found;
  }
}
