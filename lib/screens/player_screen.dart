import 'dart:io' show File;

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/audio_analysis.dart';
import '../models/video_project.dart';
import '../services/project_store.dart';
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
  late List<TranscriptSegment> _segments;

  VideoProject get _project => widget.project;

  @override
  void initState() {
    super.initState();
    _segments = [...?_project.transcript];

    _controller = _project.path != null
        ? VideoPlayerController.file(File(_project.path!))
        : VideoPlayerController.networkUrl(
            Uri.dataFromBytes(_project.bytes!, mimeType: 'video/mp4'),
          );

    _controller.initialize().then((_) {
      if (!mounted) return;
      ProjectStore.instance.setDuration(_project.id, _controller.value.duration);
      setState(() {});
    }).catchError((Object e) {
      if (!mounted) return;
      setState(() => _playerError = 'Impossible de lire cette vidéo.');
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _togglePlay() {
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
    setState(() {
      _isAnalyzing = true;
      _analysisError = null;
      _segments = [];
      _progress = null;
    });

    try {
      final segments = await LocalTranscriptionService().transcribe(
        path: _project.path,
        bytes: _project.bytes,
        videoName: _project.name,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
        // Les phrases s'affichent au fur et à mesure.
        onSegment: (s) {
          if (mounted) setState(() => _segments.add(s));
        },
      );
      _project.transcript = segments;
      if (!mounted) return;
      setState(() {
        _segments = [...segments];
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
                : _segments.isEmpty
                    ? 'Analyser la vidéo'
                    : 'Relancer l’analyse'),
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
        if (_analysisError != null) ...[
          const SizedBox(height: 12),
          Text('Erreur : $_analysisError',
              style: const TextStyle(color: Colors.redAccent)),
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
                  ? () => _controller.seekTo(s.start)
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
