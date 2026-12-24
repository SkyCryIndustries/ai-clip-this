import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/compilation.dart';
import '../services/preview_timeline.dart';
import '../models/video_project.dart' show formatDuration;
import '../theme/app_colors.dart';
import '../widgets/blur_popup.dart';

/// Regarde la compilation en entier avant de l'exporter : les extraits
/// choisis sont enchaînés directement depuis la vidéo d'origine, sans rien
/// calculer. Retourne `true` si l'utilisateur veut l'exporter.
Future<bool> showCompilationPreview(
  BuildContext context, {
  required VideoPlayerController controller,
  required List<ReelPart> parts,
}) async =>
    await showBlurDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PreviewDialog(controller: controller, parts: parts),
    ) ??
    false;

class PreviewDialog extends StatefulWidget {
  const PreviewDialog({
    super.key,
    required this.controller,
    required this.parts,
  });

  /// Lecteur déjà ouvert de l'écran de la vidéo.
  final VideoPlayerController controller;
  final List<ReelPart> parts;

  @override
  State<PreviewDialog> createState() => _PreviewDialogState();
}

class _PreviewDialogState extends State<PreviewDialog> {
  late final _timeline = PreviewTimeline(widget.parts);
  VideoPlayerController get _controller => widget.controller;

  int _index = 0;
  bool _finished = false;

  /// Saut en cours : la position annoncée n'est pas encore fiable.
  bool _seeking = false;

  /// Le lecteur est bien arrivé dans l'extrait. Juste après un saut, il peut
  /// encore annoncer l'ancienne position ; on croirait l'extrait fini.
  bool _arrived = false;
  Timer? _arrivalTimeout;

  /// Numéro du dernier saut demandé : les précédents sont abandonnés.
  int _jump = 0;

  /// Position du curseur pendant qu'on le fait glisser.
  Duration? _dragging;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTick);
    _goTo(0, _timeline.parts.first.start, play: true);
  }

  @override
  void dispose() {
    _jump++;
    _arrivalTimeout?.cancel();
    _controller.removeListener(_onTick);
    _controller.pause();
    super.dispose();
  }

  void _onTick() {
    if (!mounted) return;
    setState(() {});
    if (_seeking || _finished) return;

    final value = _controller.value;
    final part = _timeline.parts[_index];
    if (!_arrived) {
      const margin = Duration(seconds: 1);
      _arrived =
          value.position >= part.start - margin && value.position < part.end;
      if (!_arrived) return;
    }
    if (value.position >= part.end || value.isCompleted) _next();
  }

  Future<void> _next() async {
    if (_index + 1 < _timeline.parts.length) {
      await _goTo(_index + 1, _timeline.parts[_index + 1].start, play: true);
    } else {
      _finished = true;
      await _controller.pause();
      if (mounted) setState(() {});
    }
  }

  Future<void> _goTo(int index, Duration source, {required bool play}) async {
    final jump = ++_jump;
    _index = index;
    _finished = false;
    _seeking = true;
    _arrived = false;
    _arrivalTimeout?.cancel();
    // Arrivé au bout du fichier, le lecteur se replace lui-même à la fin :
    // on attend qu'il ait terminé avant de sauter ailleurs.
    if (_controller.value.isCompleted) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (jump != _jump) return;
    }
    await _controller.seekTo(source);
    if (jump != _jump) return;
    if (play) await _controller.play();
    if (jump != _jump || !mounted) return;
    _seeking = false;
    // Sécurité : si le lecteur n'annonce jamais une position dans
    // l'extrait, on ne reste pas bloqué.
    _arrivalTimeout = Timer(const Duration(seconds: 2), () => _arrived = true);
    setState(() {});
  }

  void _togglePlay() {
    if (_finished) {
      _goTo(0, _timeline.parts.first.start, play: true);
    } else if (_controller.value.isPlaying) {
      _controller.pause();
    } else {
      _controller.play();
    }
  }

  void _skip(int delta) {
    final index = (_index + delta).clamp(0, _timeline.parts.length - 1);
    _goTo(index, _timeline.parts[index].start, play: true);
  }

  void _scrub(Duration position) {
    final (index, source) = _timeline.toSource(position);
    final play = _controller.value.isPlaying || _finished;
    _dragging = null;
    _goTo(index, source, play: play);
  }

  Duration get _position {
    if (_dragging != null) return _dragging!;
    if (_finished) return _timeline.total;
    if (_seeking || !_arrived) return _timeline.startOf(_index);
    return _timeline.toPreview(_index, _controller.value.position);
  }

  @override
  Widget build(BuildContext context) {
    final position = _position;
    final total = _timeline.total;
    final count = _timeline.parts.length;
    final part = _timeline.parts[_index];
    final value = _controller.value;

    // Téléphone couché : la vidéo en grand à gauche, les boutons à droite.
    final screen = MediaQuery.sizeOf(context);
    final sideBySide = screen.height < 500 && screen.width > screen.height;

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Aperçu de la compilation',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          IconButton(
            tooltip: 'Fermer',
            onPressed: () => Navigator.of(context).pop(false),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
    final video = ColoredBox(
      color: Colors.black,
      child: GestureDetector(
        onTap: _togglePlay,
        child: Center(
          heightFactor: sideBySide ? null : 1,
          child: AspectRatio(
            aspectRatio: value.aspectRatio,
            child: VideoPlayer(_controller),
          ),
        ),
      ),
    );
    final controls = [
      Slider(
        value: position.inMilliseconds
            .clamp(0, total.inMilliseconds)
            .toDouble(),
        max: total.inMilliseconds.toDouble(),
        activeColor: AppColors.accent,
        onChanged: (v) =>
            setState(() => _dragging = Duration(milliseconds: v.round())),
        onChangeEnd: (v) => _scrub(Duration(milliseconds: v.round())),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Extrait ${_index + 1} / $count · ${part.reason}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${formatDuration(position)} / ${formatDuration(total)}',
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: 'Extrait précédent',
            onPressed: _index > 0 ? () => _skip(-1) : null,
            icon: const Icon(Icons.skip_previous),
          ),
          IconButton(
            tooltip: _finished
                ? 'Revoir'
                : value.isPlaying
                ? 'Pause'
                : 'Lire',
            onPressed: _togglePlay,
            iconSize: 44,
            color: AppColors.accentLight,
            icon: Icon(
              _finished
                  ? Icons.replay_circle_filled
                  : value.isPlaying
                  ? Icons.pause_circle_filled
                  : Icons.play_circle_filled,
            ),
          ),
          IconButton(
            tooltip: 'Extrait suivant',
            onPressed: _index + 1 < count ? () => _skip(1) : null,
            icon: const Icon(Icons.skip_next),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: FilledButton.icon(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.button,
            foregroundColor: Colors.white,
          ),
          icon: const Icon(Icons.file_upload_outlined),
          label: const Text('Exporter'),
        ),
      ),
    ];

    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: EdgeInsets.all(sideBySide ? 6 : 12),
      clipBehavior: Clip.antiAlias,
      child: sideBySide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: video),
                SizedBox(
                  width: 250,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [header, ...controls],
                    ),
                  ),
                ),
              ],
            )
          : ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  Flexible(child: video),
                  ...controls,
                ],
              ),
            ),
    );
  }
}
