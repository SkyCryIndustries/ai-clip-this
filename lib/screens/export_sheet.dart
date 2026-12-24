import 'package:material_ui/material_ui.dart';

import '../models/video_format.dart';
import '../models/video_project.dart';
import '../services/background/background_work.dart';
import '../services/export/clip_exporter.dart';
import '../services/export_command.dart';
import '../services/project_store.dart';
import '../theme/app_colors.dart';
import '../widgets/blur_popup.dart';

/// Construit l'export avec les choix faits dans la fenêtre.
typedef ExportRequestBuilder = ExportRequest Function(
  VideoFormat format,
  FrameMode frame,
  bool subtitles,
);

/// Ouvre la fenêtre d'export d'un clip. [sourceAspectRatio] : forme de la
/// vidéo d'origine, pour ne proposer un cadrage que s'il sert à quelque
/// chose.
Future<void> showExportSheet(
  BuildContext context, {
  required String title,
  required String detail,
  required VideoProject project,
  required double? sourceAspectRatio,
  required ExportRequestBuilder request,
}) {
  return showBlurSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => ExportSheet(
      title: title,
      detail: detail,
      project: project,
      sourceAspectRatio: sourceAspectRatio,
      request: request,
    ),
  );
}

/// Choix du format, du cadrage et des sous-titres, puis export.
class ExportSheet extends StatefulWidget {
  const ExportSheet({
    super.key,
    required this.title,
    required this.detail,
    required this.project,
    required this.sourceAspectRatio,
    required this.request,
  });

  final String title;
  final String detail;
  final VideoProject project;
  final double? sourceAspectRatio;
  final ExportRequestBuilder request;

  @override
  State<ExportSheet> createState() => _ExportSheetState();
}

enum _Stage { options, exporting, done }

class _ExportSheetState extends State<ExportSheet> {
  final ClipExporter _exporter = ClipExporter();

  late VideoFormat _format = widget.project.videoFormat;
  FrameMode _frame = FrameMode.blurredBackground;

  /// La vidéo a déjà la forme du format choisi : rien à recadrer.
  bool get _sameShape => _format.matches(widget.sourceAspectRatio);

  /// « environ 180 Mo », « environ 2,7 Go ».
  String get _sizeNote {
    final request = _request();
    final mb = request.estimatedMegabytes;
    final size = mb >= 1000
        ? '${(mb / 1000).toStringAsFixed(1).replaceAll('.', ',')} Go'
        : '$mb Mo';
    // Les lots et la vidéo finale existent un moment en même temps.
    final twice = mb >= 1000 && request.parts.length > maxPartsPerPass;
    return 'Taille : environ $size.'
        '${twice ? ' Prévois le double de place libre pendant le montage.' : ''}';
  }

  ExportRequest _request({bool subtitles = false}) =>
      widget.request(_format, _sameShape ? FrameMode.fit : _frame, subtitles);

  void _setFormat(VideoFormat format) {
    // Le nom proposé suit le format, sauf si l'utilisateur l'a changé.
    final untouched = _name.text == _request().defaultName;
    setState(() => _format = format);
    if (untouched) _name.text = _request().defaultName;
    widget.project.videoFormat = format;
    ProjectStore.instance.changed(widget.project);
  }

  /// Nom de la vidéo, modifiable.
  late final TextEditingController _name = TextEditingController(
    text: _request().defaultName,
  );
  late bool _subtitles = _hasTranscript;
  _Stage _stage = _Stage.options;
  double _progress = 0;
  String? _error;
  ExportedClip? _result;
  Duration? _took;

  bool get _hasTranscript => (widget.project.transcript ?? []).isNotEmpty;

  @override
  void dispose() {
    _name.dispose();
    if (_stage == _Stage.exporting) _exporter.cancel();
    super.dispose();
  }

  Future<void> _export() async {
    setState(() {
      _stage = _Stage.exporting;
      _progress = 0;
      _error = null;
    });
    final watch = Stopwatch()..start();
    final request = _request(subtitles: _subtitles && _hasTranscript)
      ..customName = _name.text;
    final title = 'Export de « ${request.fileName} »';
    // L'export continue si l'app passe en arrière-plan.
    await BackgroundWork.begin(title);
    var finished = false;
    try {
      final result = await _exporter.export(
        request,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
          BackgroundWork.update(title, 'Montage : ${(p * 100).round()} %');
        },
      );
      finished = true;
      await BackgroundWork.end('Export terminé : ${result.fileName}');
      if (!mounted) return;
      setState(() {
        _result = result;
        _took = watch.elapsed;
        _stage = _Stage.done;
      });
    } on ExportCancelled {
      if (!finished) await BackgroundWork.end('Export arrêté');
      if (mounted) setState(() => _stage = _Stage.options);
    } catch (e) {
      if (!finished) await BackgroundWork.end('Export interrompu');
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _stage = _Stage.options;
      });
    }
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _exporter.save(_result!);
      messenger.showSnackBar(const SnackBar(content: Text('Clip enregistré.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Échec : $e')));
    }
  }

  Future<void> _share() async {
    final messenger = ScaffoldMessenger.of(context);
    final shared = await _exporter.share(_result!);
    if (!shared) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Partage indisponible ici : utilise « '
            '${_exporter.saveLabel} ».',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          22,
          18,
          22,
          22 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              widget.detail,
              style: const TextStyle(
                color: AppColors.accentLight,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 18),
            ...switch (_stage) {
              _Stage.options => _options(),
              _Stage.exporting => _exporting(),
              _Stage.done => _done(),
            },
          ],
        ),
      ),
    );
  }

  List<Widget> _options() => [
    TextField(
      controller: _name,
      decoration: const InputDecoration(
        labelText: 'Nom de la vidéo',
        suffixText: '.mp4',
        border: OutlineInputBorder(),
        isDense: true,
      ),
    ),
    const SizedBox(height: 16),
    const Text('Format', style: TextStyle(color: Colors.white70, fontSize: 13)),
    const SizedBox(height: 8),
    VideoFormatPicker(value: _format, onChanged: _setFormat),
    if (!_sameShape) ...[
      const SizedBox(height: 16),
      const Text(
        'Cadrage',
        style: TextStyle(color: Colors.white70, fontSize: 13),
      ),
      const SizedBox(height: 8),
      SizedBox(
        width: double.infinity,
        child: SegmentedButton<FrameMode>(
          segments: [
            for (final f in FrameMode.choices)
              ButtonSegment(value: f, label: Text(f.label)),
          ],
          selected: {_frame},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _frame = s.first),
        ),
      ),
      const SizedBox(height: 6),
      Text(
        _frame.description,
        style: const TextStyle(color: Colors.white38, fontSize: 12),
      ),
    ],
    const SizedBox(height: 10),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: _subtitles && _hasTranscript,
      onChanged: _hasTranscript ? (v) => setState(() => _subtitles = v) : null,
      activeThumbColor: AppColors.accent,
      title: const Text('Sous-titres incrustés'),
      subtitle: Text(
        _hasTranscript
            ? 'Le mot prononcé est surligné en jaune.'
            : 'Disponible après une analyse complète.',
        style: const TextStyle(color: Colors.white38, fontSize: 12),
      ),
    ),
    if (_error != null) ...[
      const SizedBox(height: 6),
      Text(
        'Erreur : $_error',
        maxLines: 6,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Colors.redAccent, fontSize: 12),
      ),
    ],
    const SizedBox(height: 10),
    Text(_sizeNote,
        style: const TextStyle(color: Colors.white38, fontSize: 12)),
    const SizedBox(height: 14),
    SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: _export,
        icon: const Icon(Icons.movie_creation_outlined),
        label: const Text('Exporter la vidéo'),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.button,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
        ),
      ),
    ),
  ];

  List<Widget> _exporting() => [
    Text(
      _progress == 0
          ? 'Préparation…'
          : 'Montage en cours : ${(_progress * 100).round()} %',
      style: const TextStyle(color: Colors.white70),
    ),
    const SizedBox(height: 10),
    LinearProgressIndicator(
      value: _progress == 0 ? null : _progress,
      color: AppColors.accent,
      backgroundColor: Colors.white10,
    ),
    const SizedBox(height: 14),
    TextButton.icon(
      onPressed: () => _exporter.cancel(),
      icon: const Icon(Icons.stop_circle_outlined),
      label: const Text('Arrêter'),
    ),
  ];

  List<Widget> _done() => [
    Row(
      children: [
        const Icon(Icons.check_circle, color: Colors.greenAccent),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'C’est prêt ! (${_took!.inSeconds} s)\n${_result!.fileName}',
            style: const TextStyle(color: Colors.white70),
          ),
        ),
      ],
    ),
    const SizedBox(height: 16),
    SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: _save,
        icon: const Icon(Icons.download),
        label: Text(_exporter.saveLabel),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.button,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    ),
    const SizedBox(height: 8),
    SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: _share,
        icon: const Icon(Icons.ios_share),
        label: Text('Partager (${_format.label}…)'),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    ),
    TextButton(
      onPressed: () => setState(() => _stage = _Stage.options),
      child: const Text('Exporter autrement'),
    ),
  ];
}

/// Choix du format de sortie : TikTok (vertical) ou YouTube (horizontal).
class VideoFormatPicker extends StatelessWidget {
  const VideoFormatPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final VideoFormat value;
  final ValueChanged<VideoFormat>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<VideoFormat>(
            segments: [
              for (final f in VideoFormat.values)
                ButtonSegment(
                  value: f,
                  icon: Icon(
                    f == VideoFormat.vertical
                        ? Icons.stay_current_portrait
                        : Icons.stay_current_landscape,
                  ),
                  label: Text(f.label),
                ),
            ],
            selected: {value},
            showSelectedIcon: false,
            onSelectionChanged: onChanged == null
                ? null
                : (s) => onChanged!(s.first),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value.description,
          style: const TextStyle(color: Colors.white38, fontSize: 12),
        ),
      ],
    );
  }
}
