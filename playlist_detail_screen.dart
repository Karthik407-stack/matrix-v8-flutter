import 'package:flutter/material.dart';
import '../models/models.dart';
import '../theme/matrix_theme.dart';
import '../widgets/matrix_animations.dart';

/// Full playlist detail screen showing every song inside (300+ songs easily scrollable),
/// with in-playlist search, sort, play any song directly, drag-to-reorder, remove,
/// export, and background re-match for unmatched imported tracks.
class PlaylistDetailScreen extends StatefulWidget {
  final PlaylistItem playlist;
  final MatrixSettings settings;
  final Track? currentTrack;
  final bool playing;
  final Set<String> likedIds;
  final void Function(int originalIndex, {bool shuffle}) onPlayFrom;
  final void Function(Track t) onToggleLike;
  final void Function(int oldIndex, int newIndex) onReorder;
  final void Function(Track t) onRemove;
  final void Function(String format) onExport;
  final VoidCallback? onRematchMissing;
  final VoidCallback? onRescanLocal;

  const PlaylistDetailScreen({
    super.key,
    required this.playlist,
    required this.settings,
    required this.currentTrack,
    required this.playing,
    required this.likedIds,
    required this.onPlayFrom,
    required this.onToggleLike,
    required this.onReorder,
    required this.onRemove,
    required this.onExport,
    this.onRematchMissing,
    this.onRescanLocal,
  });

  @override
  State<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends State<PlaylistDetailScreen> {
  String _query = '';
  late String _sort;

  @override
  void initState() {
    super.initState();
    _sort = widget.settings.defaultPlaylistSort;
  }

  List<Track> _visibleTracks() {
    var list = List<Track>.from(widget.playlist.tracks);
    if (_query.trim().isNotEmpty) {
      final q = _query.trim().toLowerCase();
      list = list
          .where((t) =>
              t.title.toLowerCase().contains(q) ||
              t.artist.toLowerCase().contains(q) ||
              t.album.toLowerCase().contains(q))
          .toList();
    }
    switch (_sort) {
      case 'title':
        list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        break;
      case 'artist':
        list.sort((a, b) => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()));
        break;
      case 'album':
        list.sort((a, b) => a.album.toLowerCase().compareTo(b.album.toLowerCase()));
        break;
      case 'duration':
        list.sort((a, b) => b.durationSec.compareTo(a.durationSec));
        break;
      default:
        break;
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final accent = MatrixTheme.accentOf(widget.settings);
    final pl = widget.playlist;
    final items = _visibleTracks();
    final unmatched = pl.tracks.where((t) => !t.isPlayable).length;

    return Container(
      decoration: BoxDecoration(gradient: MatrixTheme.backgroundGradient(widget.settings)),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: Text(pl.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            if (pl.isSystemLocal && widget.onRescanLocal != null)
              IconButton(
                tooltip: 'Rescan Local Audio',
                onPressed: () {
                  widget.onRescanLocal?.call();
                  setState(() {});
                },
                icon: const Icon(Icons.refresh_rounded),
              ),
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'rematch') {
                  widget.onRematchMissing?.call();
                } else {
                  widget.onExport(v);
                }
              },
              itemBuilder: (_) => [
                if (!pl.isSystemLocal && unmatched > 0)
                  PopupMenuItem(value: 'rematch', child: Text('Re-match $unmatched missing')),
                const PopupMenuItem(value: 'csv', child: Text('Export CSV')),
                const PopupMenuItem(value: 'txt', child: Text('Export TXT')),
                const PopupMenuItem(value: 'json', child: Text('Export JSON')),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${pl.tracks.length} songs • ${pl.playableCount} playable • ${pl.formattedTotalDuration}',
                    style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12),
                  ),
                  if (unmatched > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '$unmatched track(s) matching in background — playable tracks work right now.',
                        style: TextStyle(color: accent, fontSize: 11),
                      ),
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.black),
                        onPressed: pl.tracks.isEmpty ? null : () => widget.onPlayFrom(0),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Play All'),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: pl.tracks.isEmpty ? null : () => widget.onPlayFrom(0, shuffle: true),
                        icon: const Icon(Icons.shuffle_rounded),
                        label: const Text('Shuffle'),
                      ),
                      const Spacer(),
                      DropdownButton<String>(
                        value: _sort,
                        underline: const SizedBox.shrink(),
                        items: const [
                          DropdownMenuItem(value: 'custom', child: Text('Order')),
                          DropdownMenuItem(value: 'title', child: Text('Title')),
                          DropdownMenuItem(value: 'artist', child: Text('Artist')),
                          DropdownMenuItem(value: 'album', child: Text('Album')),
                          DropdownMenuItem(value: 'duration', child: Text('Length')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _sort = v);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: 'Find song inside ${pl.name}...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      isDense: true,
                      filled: true,
                      fillColor: MatrixTheme.glassFill,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        pl.isSystemLocal
                            ? 'No local MP3/M4A/FLAC files found yet.\nTap refresh after granting storage permission.'
                            : 'No songs in this playlist yet.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: MatrixTheme.textMuted),
                      ),
                    )
                  : ListView.builder(
                      itemCount: items.length,
                      padding: const EdgeInsets.only(bottom: 110),
                      itemBuilder: (_, i) {
                        final t = items[i];
                        final originalIdx = pl.tracks.indexWhere((x) => x.id == t.id);
                        final isCurrent = widget.currentTrack?.id == t.id;
                        final liked = widget.likedIds.contains(t.id);
                        return ListTile(
                          dense: widget.settings.listDensity == 'compact',
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: t.artworkUrl != null
                                ? Image.network(
                                    t.artworkUrl!,
                                    width: 46,
                                    height: 46,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      width: 46,
                                      height: 46,
                                      color: MatrixTheme.surface,
                                      child: Icon(
                                        t.isLocal ? Icons.folder_rounded : Icons.music_note_rounded,
                                        color: accent,
                                      ),
                                    ),
                                  )
                                : Container(
                                    width: 46,
                                    height: 46,
                                    color: MatrixTheme.surface,
                                    child: Icon(
                                      t.isLocal ? Icons.audio_file_rounded : Icons.music_note_rounded,
                                      color: t.isPlayable ? accent : MatrixTheme.textMuted,
                                    ),
                                  ),
                          ),
                          title: Row(
                            children: [
                              if (isCurrent && widget.settings.pulsingEqBars) ...[
                                PulsingEqBars(color: accent, playing: widget.playing, height: 13),
                                const SizedBox(width: 8),
                              ],
                              Expanded(
                                child: Text(
                                  t.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w600,
                                    color: isCurrent
                                        ? accent
                                        : (t.isPlayable ? MatrixTheme.textPrimary : MatrixTheme.textMuted),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(
                            '${t.artist}${widget.settings.showSourceBadges ? ' • ${t.source.toUpperCase()}' : ''}${t.durationSec > 0 ? ' • ${t.formattedDuration}' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: MatrixTheme.textMuted, fontSize: 12),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  widget.onToggleLike(t);
                                  setState(() {});
                                },
                                icon: Icon(
                                  liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                  color: liked ? MatrixTheme.accentCoral : MatrixTheme.textMuted,
                                  size: 20,
                                ),
                              ),
                              if (!pl.isSystemLocal)
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () {
                                    widget.onRemove(t);
                                    setState(() {});
                                  },
                                  icon: const Icon(Icons.close_rounded, size: 18, color: MatrixTheme.textMuted),
                                ),
                            ],
                          ),
                          onTap: () {
                            if (originalIdx >= 0) {
                              widget.onPlayFrom(originalIdx);
                            }
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
