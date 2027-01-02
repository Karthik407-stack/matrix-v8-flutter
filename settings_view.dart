import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/models.dart';
import '../services/permissions_and_icon_service.dart';
import '../theme/matrix_theme.dart';

/// Full searchable 80+ real-settings screen with zero fake toggles.
class MatrixSettingsView extends StatefulWidget {
  final MatrixSettings settings;
  final String? userEmail;
  final int logCount;
  final List<String> logs;
  final List<Track> history;
  final VoidCallback onChanged;
  final VoidCallback onOpenTaste;
  final VoidCallback onOpenLogin;
  final VoidCallback onLogout;
  final VoidCallback onOpenEq;
  final VoidCallback onRescanLocal;
  final VoidCallback onRefreshHome;
  final VoidCallback onBackupAll;
  final VoidCallback onRestoreAll;
  final VoidCallback onCheckUpdates;
  final VoidCallback onOpenIconPicker;
  final VoidCallback onOpenPermissions;
  final VoidCallback onDetectRegion;
  final VoidCallback onClearLogs;
  final VoidCallback onClearHistory;
  final VoidCallback onResetSettings;
  final void Function(Track t) onPlayTrack;

  const MatrixSettingsView({
    super.key,
    required this.settings,
    required this.userEmail,
    required this.logCount,
    required this.logs,
    required this.history,
    required this.onChanged,
    required this.onOpenTaste,
    required this.onOpenLogin,
    required this.onLogout,
    required this.onOpenEq,
    required this.onRescanLocal,
    required this.onRefreshHome,
    required this.onBackupAll,
    required this.onRestoreAll,
    required this.onCheckUpdates,
    required this.onOpenIconPicker,
    required this.onOpenPermissions,
    required this.onDetectRegion,
    required this.onClearLogs,
    required this.onClearHistory,
    required this.onResetSettings,
    required this.onPlayTrack,
  });

  @override
  State<MatrixSettingsView> createState() => _MatrixSettingsViewState();
}

class _MatrixSettingsViewState extends State<MatrixSettingsView> {
  String _q = '';
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _m(String text) => _q.isEmpty || text.toLowerCase().contains(_q);

  void _upd(VoidCallback fn) {
    setState(fn);
    widget.onChanged();
  }

  Widget _section(String title, IconData icon) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Row(
          children: [
            Icon(icon, size: 16, color: MatrixTheme.accentOf(widget.settings)),
            const SizedBox(width: 8),
            Text(
              title.toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.4,
                color: MatrixTheme.accentOf(widget.settings),
              ),
            ),
          ],
        ),
      );

  Widget _card(List<Widget> children) {
    final visible = children.where((w) => w is! SizedBox).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: MatrixTheme.glassFill,
        borderRadius: BorderRadius.circular(widget.settings.cardRadius.clamp(10, 26)),
        border: widget.settings.glossyCardBorders ? Border.all(color: MatrixTheme.glassBorder) : null,
      ),
      child: Column(children: visible),
    );
  }

  Widget _sw(String title, String? sub, bool val, void Function(bool) onChanged, [String kw = '']) {
    if (!_m('$title ${sub ?? ''} $kw')) return const SizedBox.shrink();
    return SwitchListTile(
      dense: widget.settings.listDensity == 'compact',
      title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      subtitle: sub != null ? Text(sub, style: const TextStyle(fontSize: 11, color: MatrixTheme.textMuted)) : null,
      value: val,
      activeColor: MatrixTheme.accentOf(widget.settings),
      onChanged: (v) => _upd(() => onChanged(v)),
    );
  }

  Widget _dd<T>(String title, String? sub, T value, List<DropdownMenuItem<T>> items, void Function(T) onChanged, [String kw = '']) {
    if (!_m('$title ${sub ?? ''} $kw')) return const SizedBox.shrink();
    return ListTile(
      dense: widget.settings.listDensity == 'compact',
      title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      subtitle: sub != null ? Text(sub, style: const TextStyle(fontSize: 11, color: MatrixTheme.textMuted)) : null,
      trailing: DropdownButton<T>(
        value: value,
        underline: const SizedBox.shrink(),
        items: items,
        onChanged: (v) {
          if (v != null) _upd(() => onChanged(v));
        },
      ),
    );
  }

  Widget _sl(String title, String label, double value, double min, double max, int? divisions, void Function(double) onChanged, [String kw = '']) {
    if (!_m('$title $kw')) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              Text(label, style: TextStyle(fontSize: 12, color: MatrixTheme.accentOf(widget.settings), fontWeight: FontWeight.w700)),
            ],
          ),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            activeColor: MatrixTheme.accentOf(widget.settings),
            onChanged: (v) => _upd(() => onChanged(v)),
          ),
        ],
      ),
    );
  }

  Widget _tap(String title, String? sub, IconData icon, VoidCallback onTap, [String kw = '']) {
    if (!_m('$title ${sub ?? ''} $kw')) return const SizedBox.shrink();
    return ListTile(
      dense: widget.settings.listDensity == 'compact',
      leading: Icon(icon, size: 20, color: MatrixTheme.accentOf(widget.settings)),
      title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      subtitle: sub != null ? Text(sub, style: const TextStyle(fontSize: 11, color: MatrixTheme.textMuted)) : null,
      trailing: const Icon(Icons.chevron_right_rounded, size: 20),
      onTap: onTap,
    );
  }

  void _pickGradColor(int stop) {
    const palette = [
      0xFF1F1612, 0xFF2B1C16, 0xFF141720, 0xFF121F1D,
      0xFF1F122B, 0xFF2B121D, 0xFF0E1B2A, 0xFF1B1910,
      0xFF000000, 0xFF332018, 0xFF1E2A22, 0xFF261830,
    ];
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1715),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: palette.map((c) {
            return GestureDetector(
              onTap: () {
                _upd(() {
                  if (stop == 1) widget.settings.gradColor1 = c;
                  if (stop == 2) widget.settings.gradColor2 = c;
                  if (stop == 3) widget.settings.gradColor3 = c;
                  widget.settings.themeMode = 'custom_gradient';
                });
                Navigator.pop(ctx);
              },
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Color(c),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white30),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 170),
      children: [
        const Text('Settings', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        const Text('80+ real controls — every toggle changes Matrix live.', style: TextStyle(fontSize: 12, color: MatrixTheme.textMuted)),
        const SizedBox(height: 12),
        TextField(
          controller: _searchCtrl,
          onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
          decoration: InputDecoration(
            hintText: 'Search any setting (eq, blur, local, queue, theme)...',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _q.isNotEmpty
                ? IconButton(
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _q = '');
                    },
                    icon: const Icon(Icons.close_rounded, size: 18),
                  )
                : null,
            filled: true,
            fillColor: MatrixTheme.glassFill,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
          ),
        ),

        _section('App Icon & Permissions', Icons.apps_rounded),
        _card([
          _tap(
            'App Icon (7 Built-in Styles)',
            'Current: ${s.selectedIcon.toUpperCase()} • Tap to change launcher icon',
            Icons.app_shortcut_rounded,
            widget.onOpenIconPicker,
            'app icon logo launcher',
          ),
          _tap(
            'App Permissions',
            'Audio, Notifications & Optional Location status',
            Icons.verified_user_outlined,
            widget.onOpenPermissions,
            'permissions storage audio notification location',
          ),
          _tap(
            'Suggest Music for My Region',
            'Uses optional location for local hits (e.g. Telugu in Hyderabad)',
            Icons.location_on_outlined,
            widget.onDetectRegion,
            'location city region place music',
          ),
        ]),

        _section('Account & Cloud Sync', Icons.cloud_done_rounded),
        _card([
          _tap(
            widget.userEmail != null ? 'Signed in: ${widget.userEmail}' : 'Sign In / Create Account (Guest Mode)',
            widget.userEmail != null
                ? 'Cloud sync active for playlists, likes & settings'
                : 'Required to create or import playlists',
            Icons.person_rounded,
            widget.onOpenLogin,
            'account login email sign in guest',
          ),
          _sw('Background Cloud Sync', 'Silently sync changes without blocking UI', s.backgroundCloudSync, (v) => s.backgroundCloudSync = v, 'sync cloud'),
          if (widget.userEmail != null)
            _tap('Sign Out to Guest Mode', 'Keep local files & switch to Guest', Icons.logout_rounded, widget.onLogout, 'logout sign out'),
        ]),

        _section('Taste & Discovery Feed', Icons.auto_awesome_rounded),
        _card([
          _tap(
            'Edit Music Taste & Languages',
            '${s.selectedLanguages.join(', ')} • ${s.selectedArtists.length} artist(s)',
            Icons.tune_rounded,
            widget.onOpenTaste,
            'language telugu tamil hindi anirudh artist director',
          ),
          _dd<String>(
            'Home Feed Sort Order',
            'Control release ordering on Home',
            s.homeSortOrder,
            const [
              DropdownMenuItem(value: 'newest', child: Text('Newest → Oldest')),
              DropdownMenuItem(value: 'oldest', child: Text('Oldest → Newest')),
              DropdownMenuItem(value: 'popular', child: Text('Most Played')),
            ],
            (v) {
              s.homeSortOrder = v;
              widget.onRefreshHome();
            },
            'sort order newest',
          ),
          _sw('Strict Taste Filter on Home', 'Only show chosen languages & artists', s.filterHomeStrictlyByTaste, (v) => s.filterHomeStrictlyByTaste = v, 'filter taste'),
          _sw('Show "Because You Picked" Shelves', 'Smart artist shelves on Home', s.showBecauseYouPicked, (v) => s.showBecauseYouPicked = v, 'shelves home'),
          _tap('Refresh Personalized Feed', 'Reload latest matching releases now', Icons.refresh_rounded, widget.onRefreshHome, 'reload refresh'),
        ]),

        _section('Equalizer & Sound Engine', Icons.graphic_eq_rounded),
        _card([
          _tap('Native Android Equalizer (12 Presets)', 'Active: ${s.eqPreset} • Screen-off safe', Icons.equalizer_rounded, widget.onOpenEq, 'eq equalizer bands preset bass'),
          _sl('Bass Boost', '${s.bassBoost.toStringAsFixed(1)}', s.bassBoost, 0, 10, 20, (v) => s.bassBoost = v, 'bass boost'),
          _sl('Loudness Enhancer', '+${s.loudnessBoostDb.toStringAsFixed(1)} dB', s.loudnessBoostDb, 0, 12, 24, (v) => s.loudnessBoostDb = v, 'loudness volume boost'),
          _sl('Output Gain / Volume Norm', '${(s.volumeNorm * 100).round()}%', s.volumeNorm, 0.2, 1.0, 16, (v) => s.volumeNorm = v, 'volume normalization'),
          _sl('Playback Speed', '${s.playbackSpeed.toStringAsFixed(2)}×', s.playbackSpeed, 0.5, 2.0, 15, (v) => s.playbackSpeed = v, 'speed tempo'),
          _sw('Skip Silence Automatically', 'Trim dead silence in tracks/podcasts', s.skipSilence, (v) => s.skipSilence = v, 'silence skip'),
        ]),

        _section('Audio Quality & Playback', Icons.headphones_rounded),
        _card([
          _dd<String>(
            'Online Stream Quality',
            'Applies to JioSaavn searches & playback',
            s.streamQuality,
            const [
              DropdownMenuItem(value: '320kbps', child: Text('320 kbps (HD)')),
              DropdownMenuItem(value: '160kbps', child: Text('160 kbps (Balanced)')),
              DropdownMenuItem(value: '96kbps', child: Text('96 kbps (Data Saver)')),
            ],
            (v) => s.streamQuality = v,
            'quality bitrate',
          ),
          _dd<int>(
            'Seek Step Duration',
            'Forward / rewind button jump',
            s.seekStepSec,
            const [
              DropdownMenuItem(value: 5, child: Text('5 sec')),
              DropdownMenuItem(value: 10, child: Text('10 sec')),
              DropdownMenuItem(value: 15, child: Text('15 sec')),
              DropdownMenuItem(value: 30, child: Text('30 sec')),
            ],
            (v) => s.seekStepSec = v,
            'seek skip jump',
          ),
          _dd<int>(
            'Fade on Play / Pause',
            'Soft audio ramp duration',
            s.fadeDurationMs,
            const [
              DropdownMenuItem(value: 0, child: Text('Off')),
              DropdownMenuItem(value: 150, child: Text('150 ms')),
              DropdownMenuItem(value: 300, child: Text('300 ms')),
              DropdownMenuItem(value: 600, child: Text('600 ms')),
            ],
            (v) => s.fadeDurationMs = v,
            'fade ramp',
          ),
          _dd<String>(
            'Audio Focus Behavior',
            'When notifications or calls arrive',
            s.audioFocusMode,
            const [
              DropdownMenuItem(value: 'duck', child: Text('Duck Volume')),
              DropdownMenuItem(value: 'pause', child: Text('Pause Playback')),
            ],
            (v) => s.audioFocusMode = v,
            'focus call duck',
          ),
          _sl('Crossfade Duration', '${s.crossfadeSec}s', s.crossfadeSec.toDouble(), 0, 12, 12, (v) => s.crossfadeSec = v.round(), 'crossfade'),
          _sw('Gapless Playback', 'Seamless transition between album songs', s.gaplessPlayback, (v) => s.gaplessPlayback = v, 'gapless'),
          _sw('Preload Next Track', 'Reduce buffering between tracks', s.preloadNextTrack, (v) => s.preloadNextTrack = v, 'preload buffer'),
          _sw('Auto-Skip Unplayable Tracks', 'Never stall a playlist on broken links', s.autoSkipUnplayable, (v) => s.autoSkipUnplayable = v, 'skip unplayable'),
          _sw('Auto-Resume Last Song', 'Pick up where you left off', s.autoResumeLast, (v) => s.autoResumeLast = v, 'resume'),
          _sw('Remember Position on Long Tracks', 'Keep timestamp for long mixes/audio', s.resumeLongTrackPos, (v) => s.resumeLongTrackPos = v, 'position long'),
          _sw('Pause on Headphone Disconnect', 'Stop audio if Bluetooth/wire unplugs', s.pauseOnDisconnect, (v) => s.pauseOnDisconnect = v, 'headphone bluetooth disconnect'),
          _sw('Wi-Fi Only Streaming', 'Save mobile data (local audio always plays)', s.wifiOnlyStream, (v) => s.wifiOnlyStream = v, 'wifi data'),
          _sw('Sleep Timer: End of Song', 'Pause automatically after current track', s.sleepEndOfSong, (v) => s.sleepEndOfSong = v, 'sleep timer'),
        ]),

        _section('Queue Rules (Matrix Core)', Icons.queue_music_rounded),
        _card([
          _sw('Strict Playlist Queue Lock', 'Finish all 200-300+ songs with zero repeats before autoplay', s.strictPlaylistLock, (v) => s.strictPlaylistLock = v, 'strict playlist lock'),
          _sw('Auto Next Album', 'Continue to next album after last track ends', s.autoNextAlbum, (v) => s.autoNextAlbum = v, 'album next'),
          _sw('Autoplay After Playlist Finishes', 'Play recommended music only after full playlist ends', s.autoplayAfterPlaylist, (v) => s.autoplayAfterPlaylist = v, 'autoplay'),
          _sw('Shuffle Mode', 'Random order strictly inside current playlist/album', s.shuffleEnabled, (v) => s.shuffleEnabled = v, 'shuffle'),
          _dd<String>(
            'Repeat Mode',
            null,
            s.repeatMode,
            const [
              DropdownMenuItem(value: 'off', child: Text('Off')),
              DropdownMenuItem(value: 'all', child: Text('Repeat All')),
              DropdownMenuItem(value: 'one', child: Text('Repeat One')),
            ],
            (v) => s.repeatMode = v,
            'repeat',
          ),
          _sw('Show Up-Next Preview', 'Show next track inside player', s.showUpNextPreview, (v) => s.showUpNextPreview = v, 'preview queue'),
          _sw('Keep Queue Across Restarts', 'Restore queue when reopening app', s.keepQueueAcrossRestarts, (v) => s.keepQueueAcrossRestarts = v, 'queue restart'),
        ]),

        _section('LOCAL AUDIO Scanner', Icons.folder_copy_rounded),
        _card([
          _tap('Rescan Phone for Local Audio Now', 'Updates your automatic LOCAL AUDIO folder', Icons.find_replace_rounded, widget.onRescanLocal, 'scan mp3 local audio'),
          _sw('Auto-Scan Local Audio on Launch', 'Silently detects newly downloaded MP3s', s.autoScanLocalOnLaunch, (v) => s.autoScanLocalOnLaunch = v, 'auto scan'),
          _dd<int>(
            'Ignore Short Clips',
            'Skip tiny WhatsApp / notification sounds',
            s.minLocalDurationSec,
            const [
              DropdownMenuItem(value: 0, child: Text('Include All')),
              DropdownMenuItem(value: 15, child: Text('< 15 sec')),
              DropdownMenuItem(value: 30, child: Text('< 30 sec')),
              DropdownMenuItem(value: 60, child: Text('< 60 sec')),
            ],
            (v) => s.minLocalDurationSec = v,
            'short clip duration filter',
          ),
          _sw('Scan MP3 Files (.mp3)', null, s.scanMp3, (v) => s.scanMp3 = v, 'mp3'),
          _sw('Scan M4A Files (.m4a)', null, s.scanM4a, (v) => s.scanM4a = v, 'm4a'),
          _sw('Scan FLAC Lossless (.flac)', null, s.scanFlac, (v) => s.scanFlac = v, 'flac'),
          _sw('Scan WAV Files (.wav)', null, s.scanWav, (v) => s.scanWav = v, 'wav'),
          _sw('Scan OGG Files (.ogg)', null, s.scanOgg, (v) => s.scanOgg = v, 'ogg'),
        ]),

        _section('Playlist & Import Engine', Icons.file_download_done_rounded),
        _card([
          _sw('Background Auto-Match Imports', 'Silently match CSV/TXT songs to JioSaavn streams', s.bgAutoMatchImports, (v) => s.bgAutoMatchImports = v, 'csv match background'),
          _dd<String>(
            'Auto-Match Quality',
            'Speed vs quality for large 300+ song imports',
            s.matchQuality,
            const [
              DropdownMenuItem(value: '160kbps', child: Text('Fast (160 kbps)')),
              DropdownMenuItem(value: '320kbps', child: Text('Best (320 kbps)')),
            ],
            (v) => s.matchQuality = v,
            'match quality',
          ),
          _sw('Skip Duplicate Songs on Import', null, s.skipDuplicateImports, (v) => s.skipDuplicateImports = v, 'duplicate'),
          _dd<String>(
            'Default Playlist Sort',
            null,
            s.defaultPlaylistSort,
            const [
              DropdownMenuItem(value: 'custom', child: Text('Custom Order')),
              DropdownMenuItem(value: 'title', child: Text('Title A–Z')),
              DropdownMenuItem(value: 'artist', child: Text('Artist A–Z')),
              DropdownMenuItem(value: 'album', child: Text('Album A–Z')),
              DropdownMenuItem(value: 'duration', child: Text('Duration')),
            ],
            (v) => s.defaultPlaylistSort = v,
            'playlist sort',
          ),
          _dd<int>(
            'Max Auto-Match Retries',
            null,
            s.maxMatchRetries,
            const [
              DropdownMenuItem(value: 1, child: Text('1 try')),
              DropdownMenuItem(value: 2, child: Text('2 tries')),
              DropdownMenuItem(value: 3, child: Text('3 tries')),
            ],
            (v) => s.maxMatchRetries = v,
            'retry',
          ),
          _sw('Confirm Before Removing Song', null, s.confirmRemoveTrack, (v) => s.confirmRemoveTrack = v, 'confirm remove'),
        ]),

        _section('Visuals, Theme & Animations', Icons.palette_rounded),
        _card([
          _dd<String>(
            'Background Theme',
            null,
            s.themeMode,
            const [
              DropdownMenuItem(value: 'liquid_glass', child: Text('Liquid Glass')),
              DropdownMenuItem(value: 'obsidian', child: Text('Pure Obsidian')),
              DropdownMenuItem(value: 'oled_black', child: Text('OLED True Black')),
              DropdownMenuItem(value: 'custom_gradient', child: Text('3-Stop Gradient')),
            ],
            (v) => s.themeMode = v,
            'theme oled obsidian gradient',
          ),
          _dd<String>(
            'Accent Color Theme',
            'Re-tints buttons, bars & glow across Matrix',
            s.accentTheme,
            const [
              DropdownMenuItem(value: 'amber', child: Text('Warm Amber')),
              DropdownMenuItem(value: 'coral', child: Text('Sunset Coral')),
              DropdownMenuItem(value: 'emerald', child: Text('Emerald')),
              DropdownMenuItem(value: 'cyan', child: Text('Electric Cyan')),
              DropdownMenuItem(value: 'violet', child: Text('Soft Violet')),
              DropdownMenuItem(value: 'rose', child: Text('Rose Quartz')),
            ],
            (v) => s.accentTheme = v,
            'accent color',
          ),
          if (s.themeMode == 'custom_gradient') ...[
            _tap('Gradient Stop 1 (Top)', 'Tap to pick color', Icons.color_lens_rounded, () => _pickGradColor(1), 'gradient color'),
            _tap('Gradient Stop 2 (Middle)', 'Tap to pick color', Icons.color_lens_rounded, () => _pickGradColor(2), 'gradient color'),
            _tap('Gradient Stop 3 (Bottom)', 'Tap to pick color', Icons.color_lens_rounded, () => _pickGradColor(3), 'gradient color'),
          ],
          _sl('Glass Blur Intensity', '${s.blurIntensity.round()} px', s.blurIntensity, 0, 28, 14, (v) => s.blurIntensity = v, 'blur glass'),
          _sl('Card Corner Radius', '${s.cardRadius.round()} px', s.cardRadius, 8, 28, 10, (v) => s.cardRadius = v, 'radius corners'),
          _dd<String>(
            'Artwork Corner Style',
            null,
            s.artworkShape,
            const [
              DropdownMenuItem(value: 'rounded', child: Text('Rounded')),
              DropdownMenuItem(value: 'square', child: Text('Soft Square')),
              DropdownMenuItem(value: 'vinyl', child: Text('Vinyl Circle')),
            ],
            (v) => s.artworkShape = v,
            'artwork shape vinyl',
          ),
          _dd<String>(
            'Animation Speed',
            null,
            s.animationSpeed,
            const [
              DropdownMenuItem(value: 'smooth', child: Text('Smooth (Editorial)')),
              DropdownMenuItem(value: 'snappy', child: Text('Snappy')),
              DropdownMenuItem(value: 'reduced', child: Text('Reduced Motion')),
            ],
            (v) => s.animationSpeed = v,
            'animation motion speed',
          ),
          _dd<String>(
            'List Row Density',
            null,
            s.listDensity,
            const [
              DropdownMenuItem(value: 'comfortable', child: Text('Comfortable')),
              DropdownMenuItem(value: 'compact', child: Text('Compact')),
            ],
            (v) => s.listDensity = v,
            'density compact',
          ),
          _dd<String>(
            'Mini-Player Style',
            null,
            s.miniPlayerStyle,
            const [
              DropdownMenuItem(value: 'standard', child: Text('Standard')),
              DropdownMenuItem(value: 'compact', child: Text('Slim Compact')),
            ],
            (v) => s.miniPlayerStyle = v,
            'mini player',
          ),
          _sl('Font Scale', '${(s.fontScale * 100).round()}%', s.fontScale, 0.9, 1.15, 5, (v) => s.fontScale = v, 'font text size'),
          _sw('Dynamic Album-Art Glow', 'Tint Now Playing using current artwork', s.dynamicArtGlow, (v) => s.dynamicArtGlow = v, 'glow tint'),
          _sw('Hero Artwork Morph Transition', 'Smooth cover expansion into Now Playing', s.heroTransitions, (v) => s.heroTransitions = v, 'hero transition'),
          _sw('Pulsing Equalizer Bars', 'Animated bars next to playing song', s.pulsingEqBars, (v) => s.pulsingEqBars = v, 'pulsing bars'),
          _sw('Warm Shimmer Loading', 'Editorial skeleton placeholders while loading', s.shimmerLoading, (v) => s.shimmerLoading = v, 'shimmer loading'),
          _sw('Vinyl Spin in Player', 'Gentle artwork motion when playing', s.vinylSpinInPlayer, (v) => s.vinylSpinInPlayer = v, 'vinyl spin'),
          _sw('Glossy Card Borders', 'Crisp liquid-glass edge highlight', s.glossyCardBorders, (v) => s.glossyCardBorders = v, 'border glass'),
          _sw('Show Mini Progress Bar', 'Thin playback line inside mini-player', s.showMiniProgressBar, (v) => s.showMiniProgressBar = v, 'progress bar'),
          _sw('Show Source Badges', 'Label JioSaavn / Audius / Local tracks', s.showSourceBadges, (v) => s.showSourceBadges = v, 'badge source'),
          _sw('Show Song Credits', 'Composer, year & play count info', s.showSongCredits, (v) => s.showSongCredits = v, 'credits composer'),
          _sw('Show Synced Lyrics in Player', null, s.showLyricsOnPlayer, (v) => s.showLyricsOnPlayer = v, 'lyrics'),
          _sw('Auto-Scroll Synced Lyrics', null, s.autoScrollLyrics, (v) => s.autoScrollLyrics = v, 'lyrics scroll'),
          _sw('Show Bottom Nav Labels', null, s.floatingNavLabels, (v) => s.floatingNavLabels = v, 'nav labels'),
          _sw('Mobile Lite Mode', 'Disable heavy blur for ultra-fast battery saving', s.mobileLiteMode, (v) => s.mobileLiteMode = v, 'lite battery performance'),
          _sw('High-Contrast Text', 'Brighter muted labels outdoors', s.highContrastText, (v) => s.highContrastText = v, 'contrast accessibility'),
        ]),

        _section('Gestures & Controls', Icons.touch_app_rounded),
        _card([
          _dd<String>(
            'Haptics Level (Account-Synced)',
            null,
            s.hapticLevel,
            const [
              DropdownMenuItem(value: 'off', child: Text('Off')),
              DropdownMenuItem(value: 'light', child: Text('Light')),
              DropdownMenuItem(value: 'medium', child: Text('Medium')),
              DropdownMenuItem(value: 'heavy', child: Text('Heavy')),
            ],
            (v) => s.hapticLevel = v,
            'haptic vibration',
          ),
          _dd<String>(
            'Default Startup Tab',
            null,
            s.startupTab,
            const [
              DropdownMenuItem(value: 'home', child: Text('Home')),
              DropdownMenuItem(value: 'search', child: Text('Search')),
              DropdownMenuItem(value: 'library', child: Text('Library')),
            ],
            (v) => s.startupTab = v,
            'startup tab',
          ),
          _sw('Mini-Player Swipe Skip', 'Swipe left/right on mini-player to skip', s.miniPlayerSwipe, (v) => s.miniPlayerSwipe = v, 'swipe gesture'),
          _sw('Double-Tap Artwork to Like', 'Quick heart pop inside Now Playing', s.doubleTapArtworkLike, (v) => s.doubleTapArtworkLike = v, 'double tap like'),
          _sw('Long-Press Track to Queue Next', 'Play after current song without replacing queue', s.longPressQueueNext, (v) => s.longPressQueueNext = v, 'long press queue'),
          _sw('Show Art on Lock Screen', null, s.showArtOnLockScreen, (v) => s.showArtOnLockScreen = v, 'lock screen art'),
          _sw('Hide Notification When Paused', null, s.hideNotifWhenPaused, (v) => s.hideNotifWhenPaused = v, 'notification'),
          _sw('Keep Screen On in Player', null, s.keepScreenOn, (v) => s.keepScreenOn = v, 'screen on'),
        ]),

        _section('Privacy, Backup & Diagnostics', Icons.shield_outlined),
        _card([
          _sw('Incognito Listening Mode', 'Pause history saving temporarily', s.incognitoMode, (v) => s.incognitoMode = v, 'incognito privacy'),
          _sw('Save Listening History', 'Track recently played songs locally', s.saveListeningHistory, (v) => s.saveListeningHistory = v, 'history'),
          _tap(
            'Recently Played History',
            '${widget.history.length} saved track(s)',
            Icons.history_rounded,
            () {
              showModalBottomSheet(
                context: context,
                backgroundColor: const Color(0xFF1A1715),
                builder: (ctx) => ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Recently Played', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                        TextButton(onPressed: () { widget.onClearHistory(); Navigator.pop(ctx); }, child: const Text('Clear')),
                      ],
                    ),
                    if (widget.history.isEmpty)
                      const Padding(padding: EdgeInsets.all(20), child: Text('No songs played yet.', style: TextStyle(color: MatrixTheme.textMuted))),
                    ...widget.history.map((t) => ListTile(
                          title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(t.artist, style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12)),
                          onTap: () { Navigator.pop(ctx); widget.onPlayTrack(t); },
                        )),
                  ],
                ),
              );
            },
            'history recent',
          ),
          _tap('Export Full Backup JSON', 'Share playlists, likes & all 80+ settings', Icons.upload_rounded, widget.onBackupAll, 'backup export json'),
          _tap('Restore Backup JSON', 'Import a saved Matrix backup file', Icons.download_rounded, widget.onRestoreAll, 'restore import'),
          _tap(
            'Playback Error Log Viewer',
            '${widget.logCount} recorded events',
            Icons.bug_report_outlined,
            () {
              showModalBottomSheet(
                context: context,
                backgroundColor: const Color(0xFF1A1715),
                builder: (ctx) => Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
                      child: Row(
                        children: [
                          const Expanded(child: Text('Playback Error Log Viewer', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                          TextButton(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: widget.logs.join('\n')));
                              Navigator.pop(ctx);
                            },
                            child: const Text('Copy'),
                          ),
                          TextButton(
                            onPressed: () {
                              widget.onClearLogs();
                              Navigator.pop(ctx);
                            },
                            child: const Text('Clear'),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                        children: widget.logs.isEmpty
                            ? const [Text('No errors logged yet.', style: TextStyle(color: MatrixTheme.textMuted))]
                            : widget.logs
                                .map((l) => Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 3),
                                      child: Text(l, style: const TextStyle(fontSize: 11, fontFamily: 'monospace')),
                                    ))
                                .toList(),
                      ),
                    ),
                  ],
                ),
              );
            },
            'error log debug diagnostics',
          ),
          _tap('Check for App Updates', 'Current version: v8.5.2 MAX (checks GitHub Releases)', Icons.system_update_rounded, widget.onCheckUpdates, 'update version release'),
          _tap('Reset Settings to Defaults', 'Keeps all playlists & LOCAL AUDIO safe', Icons.restore_rounded, widget.onResetSettings, 'reset defaults'),
        ]),
      ],
    );
  }
}
