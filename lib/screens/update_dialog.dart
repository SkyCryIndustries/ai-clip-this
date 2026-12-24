import 'package:material_ui/material_ui.dart';

import '../services/update/app_version.dart';
import '../services/update/update_job.dart';
import '../services/update/update_service.dart';
import '../theme/app_colors.dart';
import '../widgets/blur_popup.dart';

/// Installe une mise à jour en affichant la progression.
/// Le téléchargement continue si on ferme la fenêtre ; la rouvrir reprend
/// l'affichage là où il en est. Un fichier déjà téléchargé est réutilisé.
Future<void> installUpdateWithDialog(
  BuildContext context,
  AvailableUpdate update,
) {
  final job = UpdateJob.instance;
  // Déjà terminé (Android : installateur fermé sans installer) ou en
  // erreur : on relance ; le fichier déjà là est réutilisé tout de suite.
  if (!job.running) job.start(update);
  return showBlurDialog<void>(
    context: context,
    builder: (_) => const _UpdateDialog(),
  );
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog();

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  final _job = UpdateJob.instance;

  @override
  void initState() {
    super.initState();
    _job.addListener(_changed);
  }

  @override
  void dispose() {
    _job.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    // Android : l'installateur est ouvert, la fenêtre peut se fermer.
    if (_job.done) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final build = _job.update?.build;
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text('Mise à jour vers la version '
          '${build == null ? '' : versionName(build)}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_job.error == null) ...[
            Text(_job.message, style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: _job.progress == 0 ? null : _job.progress,
              color: AppColors.accent,
              backgroundColor: Colors.white10,
            ),
            const SizedBox(height: 10),
            const Text(
              'Tu peux fermer cette fenêtre : le téléchargement continue.',
              style: TextStyle(color: Colors.white38, fontSize: 12),
            ),
          ] else
            Text('Erreur : ${_job.error}',
                style: const TextStyle(color: Colors.redAccent)),
        ],
      ),
      actions: [
        if (_job.error != null && _job.update != null)
          TextButton(
            onPressed: () => _job.start(_job.update!),
            child: const Text('Réessayer'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(_job.error != null ? 'Fermer' : 'Continuer en arrière-plan'),
        ),
      ],
    );
  }
}
