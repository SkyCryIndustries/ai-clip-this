import 'dart:io' show File;

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/analysis_mode.dart';
import '../models/audio_analysis.dart';
import '../models/clip_length.dart';
import '../models/video_analysis.dart';
import '../models/video_project.dart';
import '../services/highlight_detection_service.dart';
import 'export_sheet.dart';
import '../services/project_store.dart';
import '../services/quick_analysis_service.dart';
import '../services/transcription_service.dart';
import '../theme/app_colors.dart';

/// Lit une vidéo importée et lance son analyse.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.project});

  final VideoProject project;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late final VideoPlayerController _controller;
  String? _playerError;

  bool _isAnalyzing = false;
  TranscriptionProgress? _progress;
  String? _analysisError;

  /// Durée de la dernière analyse, pour comparer les deux modes.
  Duration? _analysisTime;
  late List<TranscriptSegment> _segments;
  late List<ClipCandidate> _clips;

  /// Fin du moment fort en cours de lecture : on met en pause à ce point.
  Duration? _clipEnd;

  VideoProject get _project => widget.project;

  @override
  void initState() {
    super.initState();
    _segments = [...?_project.transcript];
    _clips = [...?_project.clips];

    _controller = _project.path != null
        ? VideoPlayerController.file(File(_project.path!))
        : VideoPlayerController.networkUrl(
            Uri.dataFromBytes(_project.bytes!, mimeType: 'video/mp4'),
          );

    _controller.addListener(_stopAtClipEnd);
    _controller.initialize().then((_) {
      if (!mounted) return;
      ProjectStore.instance.setDuration(_project.id, _controller.value.duration);
      setState(() {});
    }).catchError((Object e) {
      if (!mounted) return;
      setState(() => _playerError = 'Impossible de lire cette vidéo.');
    });
  }

  void _stopAtClipEnd() {
    final end = _clipEnd;
    if (end != null && _controller.value.position >= end) {
      _clipEnd = null;
      _controller.pause();
    }
  }

  void _seek(Duration position) {
    _clipEnd = null;
    _controller.seekTo(position);
  }

  Future<void> _playClip(ClipCandidate clip) async {
    if (!_controller.value.isInitialized) return;
    await _controller.seekTo(clip.start);
    _clipEnd = clip.end;
    await _controller.play();
  }

  @override
  void dispose() {
    _controller.removeListener(_stopAtClipEnd);
    _controller.dispose();
    super.dispose();
  }

  void _togglePlay() {
    _clipEnd = null;
    final value = _controller.value;
    if (value.isPlaying) {
      _controller.pause();
    } else {
      if (value.position >= value.duration) {
        _controller.seekTo(Duration.zero);
      }
      _controller.play();
    }
  }

  Future<void> _analyze() async {
    final mode = _project.analysisMode;
    if (mode == AnalysisMode.quick && !_controller.value.isInitialized) {
      setState(() => _analysisError =
          'Attends que la vidéo soit chargée, puis relance l’analyse.');
      return;
    }

    setState(() {
      _isAnalyzing = true;
      _analysisError = null;
      _analysisTime = null;
      _segments = [];
      _clips = [];
      _progress = null;
    });
    final stopwatch = Stopwatch()..start();
    void report(TranscriptionProgress p) {
      if (mounted) setState(() => _progress = p);
    }

    try {
      if (mode == AnalysisMode.quick) {
        final result = await QuickAnalysisService().analyze(
          path: _project.path,
          bytes: _project.bytes,
          videoName: _project.name,
          videoDuration: _controller.value.duration,
          onProgress: report,
        );
        _project
          ..transcript = null
          ..loudness = result.loudness
          ..loudnessWindow = result.loudnessWindow
          ..motion = result.motion;
      } else {
        final result = await LocalTranscriptionService().transcribe(
          path: _project.path,
          bytes: _project.bytes,
          videoName: _project.name,
          videoDuration: _controller.value.isInitialized
              ? _controller.value.duration
              : null,
          onProgress: report,
          // Les phrases s'affichent au fur et à mesure.
          onSegment: (s) {
            if (mounted) setState(() => _segments.add(s));
          },
        );
        _project
          ..transcript = result.segments
          ..loudness = result.loudness
          ..loudnessWindow = result.loudnessWindow
          ..motion = null;
      }
      _project.analyzedWith = mode;

      report(const TranscriptionProgress('Recherche des moments forts…'));
      final clips = _detectClips();
      stopwatch.stop();
      if (!mounted) return;
      setState(() {
        _segments = [...?_project.transcript];
        _clips = clips;
        _analysisTime = stopwatch.elapsed;
        _isAnalyzing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _analysisError = e.toString();
        _isAnalyzing = false;
      });
    }
  }

  /// Calcule les moments forts à partir de l'analyse déjà faite.
  List<ClipCandidate> _detectClips() {
    final segments = _project.transcript ?? const <TranscriptSegment>[];
    final videoDuration = _controller.value.isInitialized
        ? _controller.value.duration
        : (segments.isEmpty ? Duration.zero : segments.last.end);
    final detector = HighlightDetectionService();
    final clips = _project.analyzedWith == AnalysisMode.quick
        ? detector.detectQuick(
            loudness: _project.loudness ?? const [],
            loudnessWindow: _project.loudnessWindow,
            motion: _project.motion ?? const [],
            motionWindow: QuickAnalysisService.motionWindow,
            videoDuration: videoDuration,
            length: _project.clipLength,
          )
        : detector.detect(
            transcript: segments,
            loudness: _project.loudness ?? const [],
            loudnessWindow: _project.loudnessWindow,
            videoDuration: videoDuration,
            length: _project.clipLength,
          );
    _project.clips = clips;
    return clips;
  }

  /// Change la longueur : les clips sont recalculés tout de suite, sans
  /// réécouter la vidéo.
  void _setClipLength(ClipLength length) {
    _project.clipLength = length;
    setState(() {
      if (_project.analyzedWith != null) _clips = _detectClips();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: Text(
          _project.name,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.5,
                minHeight: 200,
              ),
              child: Center(child: _buildVideo()),
            ),
            if (_controller.value.isInitialized) _buildControls(),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 0),
              child: _buildAnalysis(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideo() {
    if (_playerError != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 48, color: Colors.white54),
          const SizedBox(height: 12),
          Text(_playerError!, style: const TextStyle(color: Colors.white70)),
        ],
      );
    }
    if (!_controller.value.isInitialized) {
      return const CircularProgressIndicator(color: AppColors.accent);
    }
    return GestureDetector(
      onTap: _togglePlay,
      child: AspectRatio(
        aspectRatio: _controller.value.aspectRatio,
        child: VideoPlayer(_controller),
      ),
    );
  }

  Widget _buildControls() {
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: _controller,
      builder: (context, value, _) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(
            children: [
              VideoProgressIndicator(
                _controller,
                allowScrubbing: true,
                padding: const EdgeInsets.symmetric(vertical: 10),
                colors: const VideoProgressColors(
                  playedColor: AppColors.accent,
                  bufferedColor: Colors.white24,
                  backgroundColor: Colors.white10,
                ),
              ),
              Row(
                children: [
                  IconButton(
                    onPressed: _togglePlay,
                    iconSize: 36,
                    icon: Icon(value.isPlaying
                        ? Icons.pause_circle_filled
                        : Icons.play_circle_filled),
                    color: AppColors.accentLight,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${formatDuration(value.position)} / '
                    '${formatDuration(value.duration)}',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAnalysis() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Type d’analyse',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<AnalysisMode>(
            segments: [
              for (final m in AnalysisMode.values)
                ButtonSegment(value: m, label: Text(m.label)),
            ],
            selected: {_project.analysisMode},
            showSelectedIcon: false,
            onSelectionChanged: _isAnalyzing
                ? null
                : (s) => setState(() => _project.analysisMode = s.first),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _project.analysisMode.description,
          style: const TextStyle(color: Colors.white38, fontSize: 12),
        ),
        const SizedBox(height: 16),
        const Text(
          'Longueur des clips',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<ClipLength>(
            segments: [
              for (final l in ClipLength.values)
                ButtonSegment(value: l, label: Text(l.label)),
            ],
            selected: {_project.clipLength},
            showSelectedIcon: false,
            onSelectionChanged:
                _isAnalyzing ? null : (s) => _setClipLength(s.first),
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _isAnalyzing ? null : _analyze,
            icon: _isAnalyzing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome),
            label: Text(_isAnalyzing
                ? 'Analyse en cours…'
                : _project.analyzedWith == null
                    ? 'Lancer l’analyse ${_project.analysisMode.label.toLowerCase()}'
                    : 'Relancer l’analyse ${_project.analysisMode.label.toLowerCase()}'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.button,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
          ),
        ),
        if (_isAnalyzing && _progress != null) ...[
          const SizedBox(height: 12),
          Text(_progress!.message,
              style: const TextStyle(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: _progress!.fraction,
            color: AppColors.accent,
            backgroundColor: Colors.white10,
          ),
        ],
        if (!_isAnalyzing && _analysisTime != null) ...[
          const SizedBox(height: 10),
          Text(
            'Analyse ${_project.analyzedWith!.label.toLowerCase()} terminée en '
            '${_elapsed(_analysisTime!)}'
            '${_project.analyzedWith == AnalysisMode.quick && (_project.motion?.isEmpty ?? true) ? ' (son uniquement : images illisibles sur cet appareil)' : ''}.',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ],
        if (_analysisError != null) ...[
          const SizedBox(height: 12),
          Text('Erreur : $_analysisError',
              style: const TextStyle(color: Colors.redAccent)),
        ],
        if (!_isAnalyzing && _project.analyzedWith != null && _clips.isEmpty) ...[
          const SizedBox(height: 18),
          Text(
            'Aucun clip de ${_project.clipLength.label} trouvé : la vidéo est '
            'peut-être trop courte. Essaie une longueur plus courte.',
            style: const TextStyle(color: Colors.white54, fontSize: 13),
          ),
        ],
        if (_clips.isNotEmpty) ...[
          const SizedBox(height: 22),
          const Text(
            'MOMENTS FORTS',
            style: TextStyle(
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
                color: AppColors.accent),
          ),
          const SizedBox(height: 4),
          const Text(
            'Touche un clip pour le regarder, ⇧ pour l’exporter.',
            style: TextStyle(color: Colors.white38, fontSize: 12),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < _clips.length; i++)
            _ClipCard(
              rank: i + 1,
              clip: _clips[i],
              onTap: () => _playClip(_clips[i]),
              onExport: () {
                _controller.pause();
                showExportSheet(context, project: _project, clip: _clips[i]);
              },
            ),
        ],
        if (_segments.isNotEmpty) ...[
          const SizedBox(height: 22),
          const Text(
            'TRANSCRIPTION',
            style: TextStyle(
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
                color: AppColors.accent),
          ),
          const SizedBox(height: 4),
          const Text(
            'Touche une phrase pour aller à ce moment.',
            style: TextStyle(color: Colors.white38, fontSize: 12),
          ),
          const SizedBox(height: 8),
          for (final s in _segments)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: _controller.value.isInitialized
                  ? () => _seek(s.start)
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 52,
                      child: Text(formatDuration(s.start),
                          style: const TextStyle(
                              color: AppColors.accentLight, fontSize: 12)),
                    ),
                    Expanded(
                      child: Text(s.text,
                          style: const TextStyle(color: Colors.white70)),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// Carte d'un moment fort proposé.
class _ClipCard extends StatelessWidget {
  const _ClipCard({
    required this.rank,
    required this.clip,
    required this.onTap,
    required this.onExport,
  });

  final int rank;
  final ClipCandidate clip;
  final VoidCallback onTap;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    final length = clip.end - clip.start;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.heroStart,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '#$rank',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.accentLight),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        clip.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${formatDuration(clip.start)} → '
                        '${formatDuration(clip.end)} · '
                        'durée ${formatDuration(length)}',
                        style: const TextStyle(
                            color: AppColors.accentLight, fontSize: 12),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        clip.explanation,
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  children: [
                    Text(
                      clip.score.round().toString(),
                      style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.accent),
                    ),
                    const Text('/100',
                        style: TextStyle(color: Colors.white38, fontSize: 10)),
                    const SizedBox(height: 6),
                    IconButton.filled(
                      tooltip: 'Exporter pour TikTok',
                      onPressed: onExport,
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.button,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.file_upload_outlined, size: 20),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _elapsed(Duration d) {
  if (d.inMinutes == 0) return '${d.inSeconds} s';
  return '${d.inMinutes} min ${d.inSeconds.remainder(60).toString().padLeft(2, '0')} s';
}
