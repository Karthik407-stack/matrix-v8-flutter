import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import '../models/models.dart';

/// Real native Android background AudioHandler backed by just_audio + audio_service.
/// Keeps playing reliably with the screen off and provides full lock-screen controls.
class MatrixAudioHandler extends BaseAudioHandler with SeekHandler {
  final AudioPlayer player = AudioPlayer();
  final void Function()? onTrackCompleted;
  final void Function()? onSkipNext;
  final void Function()? onSkipPrevious;
  final void Function(String msg)? onLog;

  MatrixAudioHandler({
    this.onTrackCompleted,
    this.onSkipNext,
    this.onSkipPrevious,
    this.onLog,
  }) {
    _init();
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

  Future<void> playTrack(Track track, {double speed = 1.0, double volume = 1.0}) async {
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

      await player.setSpeed(speed);
      await player.setVolume(volume.clamp(0.0, 1.0));

      if (track.isLocal) {
        onLog?.call('Playing local file: ${track.title}');
        await player.setFilePath(track.localPath!);
      } else if (track.streamUrl != null && track.streamUrl!.startsWith('http')) {
        onLog?.call('Streaming (${track.source}): ${track.title}');
        await player.setUrl(track.streamUrl!);
      } else {
        onLog?.call('No playable audio source for "${track.title}". Import a local MP3/M4A or play from Audius.');
        return;
      }
      await player.play();
    } catch (e) {
      onLog?.call('Playback error on "${track.title}": $e');
    }
  }

  @override
  Future<void> play() => player.play();

  @override
  Future<void> pause() => player.pause();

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
