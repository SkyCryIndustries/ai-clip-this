import 'dart:io' show File;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/video_project.dart';
import '../services/project_store.dart';
import '../theme/app_colors.dart';

/// Lit une vidéo importée.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.project});

  final VideoProject project;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late final VideoPlayerController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = kIsWeb
        ? VideoPlayerController.networkUrl(Uri.parse(widget.project.source))
        : VideoPlayerController.file(File(widget.project.source));
    _controller.initialize().then((_) {
      if (!mounted) return;
      ProjectStore.instance
          .setDuration(widget.project.id, _controller.value.duration);
      setState(() {});
      _controller.play();
    }).catchError((Object e) {
      if (!mounted) return;
      setState(() => _error = 'Impossible de lire cette vidéo.');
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: Text(
          widget.project.name,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: Center(child: _buildVideo())),
            if (_controller.value.isInitialized) _buildControls(),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 22),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                            'L’analyse IA arrive à la prochaine étape.'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('Analyser la vidéo'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.button,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideo() {
    if (_error != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 48, color: Colors.white54),
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: Colors.white70)),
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
}
