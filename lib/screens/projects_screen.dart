import 'package:material_ui/material_ui.dart';

import '../models/video_project.dart';
import '../services/project_store.dart';
import '../services/video_import_service.dart';
import '../theme/app_colors.dart';
import '../theme/sky_theme.dart';
import '../widgets/project_tile.dart';
import '../widgets/blur_popup.dart';
import '../widgets/sky.dart';

/// Demande confirmation : l'analyse du projet sera perdue.
Future<void> _confirmDelete(BuildContext context, VideoProject project) async {
  final ok = await showBlurDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Supprimer ce projet ?'),
      content: Text(
        '« ${project.name} » et son analyse seront supprimés. '
        'Ta vidéo d’origine et tes clips exportés ne sont pas touchés.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Supprimer'),
        ),
      ],
    ),
  );
  if (ok == true) await ProjectStore.instance.remove(project.id);
}

/// Onglet « Projets » : toutes les vidéos importées.
class ProjectsScreen extends StatelessWidget {
  const ProjectsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = ProjectStore.instance;
    return Column(
      children: [
        SkyHeader(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(child: SkyTitle('Mes projets')),
              IconButton.filled(
                tooltip: 'Nouvelle vidéo',
                iconSize: 28,
                style: coralIconStyle(size: 52, cut: 15),
                onPressed: () => importAndOpenVideo(context),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: skyGutter(context)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!store.persistent) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Version web : les projets ne sont pas gardés après la '
                    'fermeture de la page. L’app Windows et Android les garde.',
                    style: TextStyle(color: AppColors.faint, fontSize: 12),
                  ),
                ],
                Expanded(
                  child: ListenableBuilder(
                    listenable: store,
                    builder: (context, _) {
                      if (store.isEmpty) {
                        return const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.video_library_outlined,
                                size: 55,
                                color: AppColors.line,
                              ),
                              SizedBox(height: 14),
                              Text(
                                'Aucun projet pour l’instant.',
                                style: TextStyle(color: AppColors.muted),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Touche + pour importer ta première vidéo.',
                                style: TextStyle(
                                  color: AppColors.faint,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        );
                      }
                      final projects = store.projects;
                      return ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        itemCount: projects.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) => SkyCard(
                          padding: const EdgeInsets.only(left: 12),
                          child: ProjectTile(
                            project: projects[i],
                            onDelete: () =>
                                _confirmDelete(context, projects[i]),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
