import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'screens/home_shell.dart';
import 'services/audio_handler.dart';
import 'theme/matrix_theme.dart';

late MatrixAudioHandler globalAudioHandler;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  globalAudioHandler = await AudioService.init(
    builder: () => MatrixAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.matrix.music.playback',
      androidNotificationChannelName: 'Matrix Music Playback',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );
  runApp(const MatrixApp());
}

class MatrixApp extends StatelessWidget {
  const MatrixApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Matrix',
      debugShowCheckedModeBanner: false,
      theme: MatrixTheme.darkTheme(),
      home: HomeShell(audioHandler: globalAudioHandler),
    );
  }
}
