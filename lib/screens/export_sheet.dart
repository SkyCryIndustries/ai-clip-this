import 'package:material_ui/material_ui.dart';

import '../services/background/background_work.dart';
import '../services/export/clip_exporter.dart';
import '../services/export_command.dart';
import '../theme/app_colors.dart';

/// Ouvre la fenêtre d'export d'un clip.
Future<void> showExportSheet(
  BuildContext context, {
  required String title,
  required String detail,
  required bool hasTranscript,
  required ExportRequest Function(FrameMode frame, bool subtitles) request,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => ExportSheet(
      title: title,
      detail: detail,
      hasTranscript: hasTranscript,
      request: request,
    ),
  );
}

/// Choix du cadrage et des sous-titres, puis export en vertical 9:16.
class ExportSheet extends StatefulWidget {
  const ExportSheet({
    super.key,
    required this.title,
    required this.detail,
    required this.hasTranscript,
    required this.request,
  });

  final String title;
  final String detail;
  final bool hasTranscript;
  final ExportRequest Function(FrameMode frame, bool subtitles) request;

  @override
  State<ExportSheet> createState() => _ExportSheetState();
}

enum _Stage { options, exporting, done }

class _ExportSheetState extends State<ExportSheet> {
  final ClipExporter _exporter = ClipExporter();

  FrameMode _frame = FrameMode.blurredBackground;

  /// Nom de la vidéo, modifiable.
  late final TextEditingController _name = TextEditingController(
    text: widget.request(_frame, false).defaultName,
  );
  late bool _subtitles = _hasTranscript;
  _Stage _stage = _Stage.options;
  double _progress = 0;
  String? _error;
  ExportedClip? _result;
  Duration? _took;

  bool get _hasTranscript => widget.hasTranscript;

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
    final request = widget.request(_frame, _subtitles && _hasTranscript)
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
      messenger.showSnackBar(SnackBar(
        content: Text('Partage indisponible ici : utilise « '
            '${_exporter.saveLabel} ».'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            22, 18, 22, 22 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title,
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(
              widget.detail,
              style: const TextStyle(color: AppColors.accentLight, fontSize: 13),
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
        const Text('Cadrage',
            style: TextStyle(color: Colors.white70, fontSize: 13)),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<FrameMode>(
            segments: [
              for (final f in FrameMode.values)
                ButtonSegment(value: f, label: Text(f.label)),
            ],
            selected: {_frame},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _frame = s.first),
          ),
        ),
        const SizedBox(height: 6),
        Text(_frame.description,
            style: const TextStyle(color: Colors.white38, fontSize: 12)),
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
          Text('Erreur : $_error',
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
        ],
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
            label: const Text('Partager (TikTok…)'),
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
