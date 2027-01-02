import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../models/models.dart';

/// Real native Android background AudioHandler backed by just_audio + audio_service
/// with native AndroidEqualizer + AndroidLoudnessEnhancer wired into the AudioPipeline.
class MatrixAudioHandler extends BaseAudioHandler with SeekHandler {
  final AndroidEqualizer? equalizer;
  final AndroidLoudnessEnhancer? loudnessEnhancer;
  late final AudioPlayer player;

  final void Function()? onTrackCompleted;
  final void Function()? onSkipNext;
  final void Function()? onSkipPrevious;
  final void Function(String msg)? onLog;

  static const Map<String, List<double>> presetCurves = {
    'Flat': [0, 0, 0, 0, 0],
    'Bass Boost': [7, 4, 0, -1, 0],
    'Mass / Cinema': [8, 5, -1, 3, 5],
    'Vocal Clear': [-2, 0, 5, 4, 1],
    'Melody / Soft': [1, 2, 3, 2, -1],
    'Pop': [2, 4, 1, 2, 4],
    'Rock': [5, 2, -2, 3, 6],
    'EDM / Party': [7, 4, -2, 3, 7],
    'Hip-Hop': [8, 5, 0, 1, 3],
    'Classical': [4, 2, -1, 2, 5],
    'Acoustic': [3, 2, 2, 3, 2],
    'Late Night': [-3, 1, 2, 1, -2],
  };

  MatrixAudioHandler._internal({
    required this.equalizer,
    required this.loudnessEnhancer,
    required this.player,
    this.onTrackCompleted,
    this.onSkipNext,
    this.onSkipPrevious,
    this.onLog,
  }) {
    _init();
  }

  factory MatrixAudioHandler({
    void Function()? onTrackCompleted,
    void Function()? onSkipNext,
    void Function()? onSkipPrevious,
    void Function(String msg)? onLog,
  }) {
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final eq = isAndroid ? AndroidEqualizer() : null;
    final loud = isAndroid ? AndroidLoudnessEnhancer() : null;
    final audioPlayer = (eq != null && loud != null)
        ? AudioPlayer(
            audioPipeline: AudioPipeline(androidAudioEffects: [eq, loud]),
          )
        : AudioPlayer();

    return MatrixAudioHandler._internal(
      equalizer: eq,
      loudnessEnhancer: loud,
      player: audioPlayer,
      onTrackCompleted: onTrackCompleted,
      onSkipNext: onSkipNext,
      onSkipPrevious: onSkipPrevious,
      onLog: onLog,
    );
  }

  Future<void> _init() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());

    player.playbackEventStream.listen((event) {
      final playing = player.playing;
      playbackState.add(
        playbackState.value.copyWith(
          controls: [
            MediaControl.skipToPrevious,
            if (playing) MediaControl.pause else MediaControl.play,
            MediaControl.skipToNext,
            MediaControl.stop,
          ],
          systemActions: const {
            MediaAction.seek,
            MediaAction.seekForward,
            MediaAction.seekBackward,
          },
          androidCompactActionIndices: const [0, 1, 2],
          processingState: const {
            ProcessingState.idle: AudioProcessingState.idle,
            ProcessingState.loading: AudioProcessingState.loading,
            ProcessingState.buffering: AudioProcessingState.buffering,
            ProcessingState.ready: AudioProcessingState.ready,
            ProcessingState.completed: AudioProcessingState.completed,
          }[player.processingState]!,
          playing: playing,
          updatePosition: player.position,
          bufferedPosition: player.bufferedPosition,
          speed: player.speed,
        ),
      );
    });

    player.processingStateStream.listen((st) {
      if (st == ProcessingState.completed) {
        onTrackCompleted?.call();
      }
    });

    player.durationStream.listen((dur) {
      final item = mediaItem.value;
      if (item != null && dur != null) {
        mediaItem.add(item.copyWith(duration: dur));
      }
    });
  }

  Future<void> setEqEnabled(bool enabled) async {
    final eq = equalizer;
    if (eq == null) return;
    try {
      await eq.setEnabled(enabled);
    } catch (_) {}
  }

  Future<void> setLoudnessBoostDb(double db) async {
    final loud = loudnessEnhancer;
    if (loud == null) return;
    try {
      await loud.setEnabled(db > 0.1);
      await loud.setTargetGain(db.clamp(0.0, 12.0));
    } catch (_) {}
  }

  Future<void> applyEqPreset(
    String presetName, {
    Map<String, List<double>> customPresets = const {},
    double bassBoost = 0.0,
  }) async {
    final eq = equalizer;
    if (eq == null) return;
    try {
      final curve = customPresets[presetName] ?? presetCurves[presetName] ?? presetCurves['Flat']!;
      await eq.setEnabled(presetName != 'Flat' || bassBoost > 0.2);
      final params = await eq.parameters;
      final bands = params.bands;
      if (bands.isEmpty) return;

      for (var i = 0; i < bands.length; i++) {
        final mappedIdx = bands.length == 1
            ? 0
            : ((i / (bands.length - 1)) * (curve.length - 1)).round();
        var desiredDb = curve[mappedIdx.clamp(0, curve.length - 1)];
        if (i == 0) desiredDb += bassBoost * 0.8;
        if (i == 1) desiredDb += bassBoost * 0.4;
        final clamped = desiredDb.clamp(params.minDecibels, params.maxDecibels);
        await bands[i].setGain(clamped);
      }
      onLog?.call('EQ applied: $presetName (${bands.length} bands)');
    } catch (_) {}
  }

  Future<void> setBandGain(int bandIndex, double gainDb) async {
    final eq = equalizer;
    if (eq == null) return;
    try {
      await eq.setEnabled(true);
      final params = await eq.parameters;
      if (bandIndex < 0 || bandIndex >= params.bands.length) return;
      final clamped = gainDb.clamp(params.minDecibels, params.maxDecibels);
      await params.bands[bandIndex].setGain(clamped);
    } catch (_) {}
  }

  Future<List<double>> readCurrentGains() async {
    final eq = equalizer;
    if (eq == null) return [0, 0, 0, 0, 0];
    try {
      final params = await eq.parameters;
      return params.bands.map((b) => b.gain).toList();
    } catch (_) {
      return [0, 0, 0, 0, 0];
    }
  }

  Future<bool> playTrack(
    Track track, {
    double speed = 1.0,
    double volume = 1.0,
    String? eqPreset,
    Map<String, List<double>> customPresets = const {},
    double bassBoost = 0.0,
    double loudnessBoostDb = 0.0,
    bool skipSilence = false,
  }) async {
    try {
      mediaItem.add(
        MediaItem(
          id: track.id,
          album: track.album,
          title: track.title,
          artist: track.artist,
          duration: track.durationSec > 0 ? Duration(seconds: track.durationSec) : null,
          artUri: (track.artworkUrl != null && track.artworkUrl!.startsWith('http'))
              ? Uri.parse(track.artworkUrl!)
              : null,
        ),
      );

      await player.setSpeed(speed.clamp(0.5, 2.0));
      _targetVolume = volume.clamp(0.0, 1.0);
      await player.setVolume(_targetVolume);
      try {
        await player.setSkipSilenceEnabled(skipSilence);
      } catch (_) {}

      if (track.isLocal) {
        onLog?.call('Playing local: ${track.title}');
        await player.setFilePath(track.localPath!);
      } else if (track.streamUrl != null && track.streamUrl!.startsWith('http')) {
        onLog?.call('Streaming (${track.source}): ${track.title}');
        await player.setUrl(track.streamUrl!);
      } else {
        onLog?.call('Unmatched track (no stream yet): ${track.title}');
        return false;
      }

      if (eqPreset != null) {
        await applyEqPreset(eqPreset, customPresets: customPresets, bassBoost: bassBoost);
      }
      await setLoudnessBoostDb(loudnessBoostDb);

      await player.play();
      return true;
    } catch (e) {
      onLog?.call('Playback error on "${track.title}": $e');
      return false;
    }
  }

  double _targetVolume = 1.0;

  Future<void> setSkipSilenceLive(bool enabled) async {
    try {
      await player.setSkipSilenceEnabled(enabled);
    } catch (_) {}
  }

  Future<void> _rampVolume(double from, double to, int durationMs) async {
    if (durationMs <= 0) {
      await player.setVolume(to.clamp(0.0, 1.0));
      return;
    }
    const steps = 6;
    final stepDelay = Duration(milliseconds: (durationMs / steps).round().clamp(10, 200));
    for (var i = 1; i <= steps; i++) {
      final v = from + (to - from) * (i / steps);
      await player.setVolume(v.clamp(0.0, 1.0));
      await Future.delayed(stepDelay);
    }
  }

  Future<void> playWithFade({int fadeMs = 150, double? volume}) async {
    if (volume != null) _targetVolume = volume.clamp(0.0, 1.0);
    if (fadeMs > 0) {
      await player.setVolume(0.0);
      await player.play();
      await _rampVolume(0.0, _targetVolume, fadeMs);
    } else {
      await player.setVolume(_targetVolume);
      await player.play();
    }
  }

  Future<void> pauseWithFade({int fadeMs = 150}) async {
    if (fadeMs > 0 && player.playing) {
      await _rampVolume(player.volume, 0.0, fadeMs);
      await player.pause();
      await player.setVolume(_targetVolume);
    } else {
      await player.pause();
    }
  }

  Future<void> fadeOutForCrossfade(int fadeMs) async {
    if (fadeMs > 0 && player.playing) {
      await _rampVolume(player.volume, 0.0, fadeMs);
    }
  }

  @override
  Future<void> play() => playWithFade(fadeMs: 120);

  @override
  Future<void> pause() => pauseWithFade(fadeMs: 120);

  @override
  Future<void> stop() async {
    await player.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> skipToNext() async => onSkipNext?.call();

  @override
  Future<void> skipToPrevious() async => onSkipPrevious?.call();
}
