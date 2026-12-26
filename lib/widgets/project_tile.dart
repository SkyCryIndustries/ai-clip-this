import 'package:material_ui/material_ui.dart';

import '../models/video_project.dart';
import '../screens/player_screen.dart';
import '../services/jobs/analysis_manager.dart';
import '../theme/app_colors.dart';
import 'sky.dart';

/// Une ligne de la liste « Mes projets ».
class ProjectTile extends StatelessWidget {
  const ProjectTile({super.key, required this.project, this.onDelete});

  final VideoProject project;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final d = project.importedAt;
    final date =
        '${d.day.toString().padLeft(2, '0')}/'
        '${d.month.toString().padLeft(2, '0')} à '
        '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
    final duration = project.duration == null
        ? ''
        : ' · ${formatDuration(project.duration!)}';

    return Material(
      color: Colors.transparent,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const SkyBadge(
          child: Icon(Icons.movie_outlined, color: AppColors.coralText),
        ),
        title: Text(
          project.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: ListenableBuilder(
          listenable: AnalysisManager.instance,
          builder: (context, _) {
            final job = AnalysisManager.instance.jobFor(project.id);
            if (job != null && job.running) {
              final f = job.progress?.fraction;
              return Text(
                'Analyse en cours…${f == null ? '' : ' ${(f * 100).round()} %'}',
                style: const TextStyle(color: AppColors.blueText, fontSize: 12),
              );
            }
            return Text(
              'Importée le $date$duration',
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            );
          },
        ),
        trailing: onDelete == null
            ? const Icon(Icons.chevron_right, color: AppColors.faint)
            : IconButton(
                tooltip: 'Retirer',
                icon: const Icon(Icons.delete_outline, color: AppColors.faint),
                onPressed: onDelete,
              ),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PlayerScreen(project: project),
          ),
        ),
      ),
    );
  }
}
