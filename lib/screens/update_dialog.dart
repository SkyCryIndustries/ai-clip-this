import 'package:material_ui/material_ui.dart';

import '../services/update/app_version.dart';
import '../services/update/update_service.dart';
import '../theme/app_colors.dart';

/// Installe une mise à jour en affichant la progression.
/// Windows : l'app se ferme et redémarre toute seule sur la nouvelle
/// version. Android : l'installateur du système s'ouvre (un appui sur
/// « Installer »).
Future<void> installUpdateWithDialog(
  BuildContext context,
  AvailableUpdate update,
) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UpdateDialog(update: update),
  );
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.update});

  final AvailableUpdate update;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  double _progress = 0;
  String _message = 'Préparation…';
  String? _error;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      await UpdateService().install(widget.update, onProgress: (p, m) {
        if (mounted) {
          setState(() {
            _progress = p;
            _message = m;
          });
        }
      });
      // Android : l'installateur est ouvert, on peut fermer la fenêtre.
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text('Mise à jour vers la version ${versionName(widget.update.build)}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_error == null) ...[
            Text(_message, style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: _progress == 0 ? null : _progress,
              color: AppColors.accent,
              backgroundColor: Colors.white10,
            ),
          ] else
            Text('Erreur : $_error',
                style: const TextStyle(color: Colors.redAccent)),
        ],
      ),
      actions: [
        if (_error != null)
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
      ],
    );
  }
}
