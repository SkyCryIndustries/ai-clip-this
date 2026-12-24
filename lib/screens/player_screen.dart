import 'dart:io' show File;

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/analysis_mode.dart';
import '../models/audio_analysis.dart';
import '../models/clip_length.dart';
import '../models/video_analysis.dart';
import '../models/video_project.dart';
import '../models/compilation.dart';
import '../models/edit_style.dart';
import '../services/analysis_pipeline.dart';
import '../services/jobs/analysis_manager.dart';
import '../services/proposals.dart';
import '../services/export/clip_exporter.dart';
import 'export_sheet.dart';
import 'preview_dialog.dart';
import '../services/project_store.dart';
import '../services/storage/project_storage.dart';
import '../services/video_import_service.dart';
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

  /// Le fichier vidéo n'est plus là où il était.
  bool _videoMissing = false;

  /// Erreur affichée avant de lancer l'analyse (vidéo pas encore prête).
  String? _localError;

  // L'analyse tourne dans AnalysisManager, indépendamment de cet écran :
  // on peut le quitter, l'analyse continue.
  AnalysisJob? get _job => AnalysisManager.instance.jobFor(_project.id);
  bool get _isAnalyzing => _job?.running ?? false;
  TranscriptionProgress? get _progress => _job?.progress;
  String? get _analysisError => _localError ?? _job?.error;

  /// Temps de la dernière analyse, étape par étape.
  AnalysisTimings? get _timings => _isAnalyzing ? null : _job?.timings;
  List<TranscriptSegment> get _segments => _isAnalyzing
      ? _job!.liveSegments
      : (_project.transcript ?? const <TranscriptSegment>[]);
  List<ClipCandidate> get _clips => _project.clips ?? const [];

  void _onJobChanged() {
    if (mounted) setState(() {});
  }

  /// Fin du moment fort en cours de lecture : on met en pause à ce point.
  Duration? _clipEnd;

  /// L'aperçu de la compilation est ouvert : il affiche déjà la vidéo,
  /// inutile de la dessiner (et de la flouter) une seconde fois derrière.
  bool _previewing = false;

  VideoProject get _project => widget.project;

  @override
  void initState() {
    super.initState();
    AnalysisManager.instance.addListener(_onJobChanged);

    if (!ProjectStore.instance.videoExists(_project) && _project.bytes == null) {
      _videoMissing = true;
    }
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
    AnalysisManager.instance.removeListener(_onJobChanged);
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
    if (!_controller.value.isInitialized) {
      setState(() => _localError =
          'Attends que la vidéo soit chargée, puis relance l’analyse.');
      return;
    }
    setState(() => _localError = null);
    await AnalysisManager.instance.start(_project, _controller.value.duration);
  }

  /// Recalcule les propositions (clips ou compilation) à partir de
  /// l'analyse déjà faite, sans relire la vidéo.
  void _recompute() {
    final duration = _controller.value.isInitialized
        ? _controller.value.duration
        : (_project.duration ?? Duration.zero);
    computeProposals(_project, duration);
  }

  /// Format court ou long : garde la durée si elle existe dans les deux.
  void _setLengthFormat(LengthFormat format) {
    _project.lengthFormat = format;
    _setClipLength(format.lengths.contains(_project.clipLength)
        ? _project.clipLength
        : format.lengths.first);
  }

  /// Change la longueur : les propositions sont recalculées tout de suite,
  /// sans réécouter la vidéo.
  void _setClipLength(ClipLength length) {
    _project.clipLength = length;
    setState(_recompute);
    ProjectStore.instance.changed(_project);
  }

  /// Forme de la vidéo d'origine, connue une fois qu'elle est chargée.
  double? get _sourceAspectRatio => _controller.value.isInitialized
      ? _controller.value.aspectRatio
      : null;

  void _setEditStyle(EditStyle style) {
    _project.editStyle = style;
    setState(_recompute);
    ProjectStore.instance.changed(_project);
  }

  /// La vidéo a été déplacée ou supprimée : l'utilisateur la retrouve,
  /// l'analyse est gardée.
  Future<void> _relinkVideo() async {
    final picked = await VideoImportService().pickVideo();
    if (picked == null || !mounted) return;
    _project.path = await ProjectStorage().keepVideo(picked.path!, _project.id);
    ProjectStore.instance.changed(_project);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
      builder: (_) => PlayerScreen(project: _project),
    ));
  }

  /// Lit un extrait de la compilation puis s'arrête.
  Future<void> _playPart(ReelPart part) =>
      _playClip(ClipCandidate(
        start: part.start,
        end: part.end,
        score: part.score,
        title: '',
        explanation: '',
      ));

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
    if (_videoMissing) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.find_in_page_outlined,
                size: 48, color: Colors.white54),
            const SizedBox(height: 12),
            const Text(
              'Vidéo introuvable : elle a peut-être été déplacée ou '
              'supprimée. L’analyse est gardée.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _relinkVideo,
              icon: const Icon(Icons.folder_open),
              label: const Text('Retrouver la vidéo'),
            ),
          ],
        ),
      );
    }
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
        child: _previewing
            ? const ColoredBox(color: Colors.black)
            : VideoPlayer(_controller),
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

  /// Regarde d'abord les extraits choisis, puis exporte si ça convient.
  Future<void> _previewCompilation(CompilationPlan plan) async {
    _clipEnd = null;
    setState(() => _previewing = true);
    final export = await showCompilationPreview(
      context,
      controller: _controller,
      parts: plan.included,
    );
    if (!mounted) return;
    setState(() => _previewing = false);
    if (export) _exportCompilation(plan);
  }

  void _exportCompilation(CompilationPlan plan) {
    _controller.pause();
    showExportSheet(
      context,
      title: 'Exporter la compilation',
      detail: '${plan.included.length} extraits · '
          '${formatDuration(plan.total)}',
      project: _project,
      sourceAspectRatio: _sourceAspectRatio,
      request: (format, frame, subtitles) => ExportRequest.compilation(
        project: _project,
        plan: plan,
        format: format,
        frame: frame,
        subtitles: subtitles,
      ),
    );
  }

  List<Widget> _buildCompilation() {
    final plan = _project.compilation;
    if (plan == null || plan.parts.isEmpty) {
      return [
        const SizedBox(height: 18),
        Text(
          'Pas assez d’extraits pour une compilation de '
          '${_project.clipLength.label}. Essaie une durée plus courte.',
          style: const TextStyle(color: Colors.white54, fontSize: 13),
        ),
      ];
    }
    final total = plan.total;
    final short = total < _project.clipLength.min;
    return [
      const SizedBox(height: 22),
      const Text(
        'COMPILATION PROPOSÉE',
        style: TextStyle(
            fontWeight: FontWeight.bold,
            letterSpacing: 1,
            color: AppColors.accent),
      ),
      const SizedBox(height: 4),
      Text(
        '${plan.included.length} extraits · ${formatDuration(total)}'
        '${short ? ' (moins que ${_project.clipLength.label} : pas assez d’extraits)' : ''}',
        style: const TextStyle(color: AppColors.accentLight, fontSize: 13),
      ),
      const SizedBox(height: 4),
      const Text(
        'Le meilleur extrait ouvre la vidéo, les autres suivent dans l’ordre. '
        'Décoche ceux que tu ne veux pas, touche ▶ pour les revoir.',
        style: TextStyle(color: Colors.white38, fontSize: 12),
      ),
      const SizedBox(height: 12),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: plan.included.isEmpty || !_controller.value.isInitialized
              ? null
              : () => _previewCompilation(plan),
          icon: const Icon(Icons.play_arrow),
          label: const Text('Regarder la compilation'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.accentLight,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ),
      const SizedBox(height: 8),
      SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: plan.included.isEmpty
              ? null
              : () => _exportCompilation(plan),
          icon: const Icon(Icons.file_upload_outlined),
          label: const Text('Exporter la compilation'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.button,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ),
      const SizedBox(height: 10),
      for (var i = 0; i < plan.parts.length; i++)
        _PartTile(
          index: i + 1,
          part: plan.parts[i],
          onToggle: (v) {
            setState(() => plan.parts[i].included = v);
            ProjectStore.instance.changed(_project);
          },
          onPlay: () => _playPart(plan.parts[i]),
          onReplace: plan.canReplace
              ? () {
                  final ok =
                      plan.replace(i, _project.clipLength.max);
                  if (!ok) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text(
                              'Aucun autre extrait adapté pour remplacer '
                              'celui-ci.')),
                    );
                    return;
                  }
                  setState(() {});
                  ProjectStore.instance.changed(_project);
                }
              : null,
        ),
    ];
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
                : (s) {
                setState(() => _project.analysisMode = s.first);
                ProjectStore.instance.changed(_project);
              },
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _project.analysisMode.description,
          style: const TextStyle(color: Colors.white38, fontSize: 12),
        ),
        const SizedBox(height: 16),
        const Text(
          'Format de la vidéo',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        const SizedBox(height: 8),
        VideoFormatPicker(
          value: _project.videoFormat,
          onChanged: (f) {
            setState(() => _project.videoFormat = f);
            ProjectStore.instance.changed(_project);
          },
        ),
        const SizedBox(height: 16),
        const Text(
          'Montage',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<EditStyle>(
            segments: [
              for (final e in EditStyle.values)
                ButtonSegment(value: e, label: Text(e.label)),
            ],
            selected: {_project.editStyle},
            showSelectedIcon: false,
            onSelectionChanged:
                _isAnalyzing ? null : (s) => _setEditStyle(s.first),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _project.editStyle.description,
          style: const TextStyle(color: Colors.white38, fontSize: 12),
        ),
        const SizedBox(height: 16),
        Text(
          _project.editStyle == EditStyle.compilation
              ? 'Durée de la compilation'
              : 'Longueur des clips',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<LengthFormat>(
            segments: [
              for (final f in LengthFormat.values)
                ButtonSegment(value: f, label: Text(f.label)),
            ],
            selected: {_project.lengthFormat},
            showSelectedIcon: false,
            onSelectionChanged:
                _isAnalyzing ? null : (s) => _setLengthFormat(s.first),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<ClipLength>(
            segments: [
              for (final l in _project.lengthFormat.lengths)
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
        if (!_isAnalyzing && _timings != null) ...[
          const SizedBox(height: 10),
          Text(
            'Analyse ${_project.analyzedWith!.label.toLowerCase()} terminée en '
            '${_elapsed(_timings!.total)} — lecture de la vidéo '
            '${_elapsed(_timings!.reading)}'
            '${_timings!.modelLoad > Duration.zero ? ', chargement du modèle ${_elapsed(_timings!.modelLoad)}' : ''}'
            '${_timings!.transcription > Duration.zero ? ', transcription ${_elapsed(_timings!.transcription)} (${_timings!.gpu ? 'carte graphique' : 'processeur'})' : ''}'
            ' (${_timings!.singlePass ? 'lecture d’une traite' : 'méthode de secours, image par image'}'
            '${(_project.signals?.cuts.length ?? 0) > 0 ? ', ${_project.signals!.cuts.length} changements de plan' : ''}).',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ],
        if (_analysisError != null) ...[
          const SizedBox(height: 12),
          Text('Erreur : $_analysisError',
              style: const TextStyle(color: Colors.redAccent)),
        ],
        if (!_isAnalyzing &&
            _project.analyzedWith != null &&
            _project.editStyle == EditStyle.compilation)
          ..._buildCompilation(),
        if (!_isAnalyzing &&
            _project.analyzedWith != null &&
            _project.editStyle == EditStyle.sequence &&
            _clips.isEmpty) ...[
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
                final clip = _clips[i];
                showExportSheet(
                  context,
                  title: 'Exporter le clip',
                  detail: '${formatDuration(clip.start)} → '
                      '${formatDuration(clip.end)}',
                  project: _project,
                  sourceAspectRatio: _sourceAspectRatio,
                  request: (format, frame, subtitles) => ExportRequest.clip(
                    project: _project,
                    clip: clip,
                    format: format,
                    frame: frame,
                    subtitles: subtitles,
                  ),
                );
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
                      tooltip: 'Exporter le clip',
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

/// Une ligne de la compilation : case à cocher, horaires, note, lecture.
class _PartTile extends StatelessWidget {
  const _PartTile({
    required this.index,
    required this.part,
    required this.onToggle,
    required this.onPlay,
    this.onReplace,
  });

  final int index;
  final ReelPart part;
  final ValueChanged<bool> onToggle;
  final VoidCallback onPlay;

  /// Affiché quand l'extrait est décoché : le remplacer par le meilleur
  /// extrait de la réserve.
  final VoidCallback? onReplace;

  @override
  Widget build(BuildContext context) {
    final faded = part.included ? 1.0 : 0.45;
    return Row(
      children: [
        Checkbox(
          value: part.included,
          activeColor: AppColors.accent,
          onChanged: (v) => onToggle(v ?? false),
        ),
        // Seules les infos de l'extrait sont estompées quand il est
        // décoché ; les boutons restent bien visibles.
        Expanded(
          child: Opacity(
            opacity: faded,
            child: Row(
              children: [
                SizedBox(
                  width: 26,
                  child: Text('$index',
                      style:
                          const TextStyle(color: Colors.white38, fontSize: 12)),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${formatDuration(part.start)} → '
                        '${formatDuration(part.end)}  ·  '
                        '${(part.length.inMilliseconds / 1000).toStringAsFixed(1)} s',
                        style: const TextStyle(fontSize: 13),
                      ),
                      Text(part.reason,
                          style: const TextStyle(
                              color: Colors.white54, fontSize: 11)),
                    ],
                  ),
                ),
                Text(part.score.round().toString(),
                    style: const TextStyle(
                        color: AppColors.accent, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: 'Revoir cet extrait',
          onPressed: onPlay,
          icon: const Icon(Icons.play_circle_outline,
              color: AppColors.accentLight),
        ),
        if (!part.included && onReplace != null)
          TextButton.icon(
            onPressed: onReplace,
            icon: const Icon(Icons.swap_horiz, size: 18),
            label: const Text('Remplacer'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.accentLight,
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
          ),
      ],
    );
  }
}
