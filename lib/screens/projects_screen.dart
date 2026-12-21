import 'package:material_ui/material_ui.dart';

import '../services/project_store.dart';
import '../services/video_import_service.dart';
import '../theme/app_colors.dart';
import '../widgets/project_tile.dart';

/// Onglet « Projets » : toutes les vidéos importées.
class ProjectsScreen extends StatelessWidget {
  const ProjectsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = ProjectStore.instance;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 30, 22, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Mes projets',
                    style:
                        TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton.filled(
                  tooltip: 'Nouvelle vidéo',
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.button,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => importAndOpenVideo(context),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Expanded(
              child: ListenableBuilder(
                listenable: store,
                builder: (context, _) {
                  if (store.isEmpty) {
                    return const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.video_library_outlined,
                              size: 55, color: Colors.white24),
                          SizedBox(height: 14),
                          Text(
                            'Aucun projet pour l’instant.',
                            style: TextStyle(color: Colors.white54),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Touche + pour importer ta première vidéo.',
                            style:
                                TextStyle(color: Colors.white38, fontSize: 12),
                          ),
                        ],
                      ),
                    );
                  }
                  final projects = store.projects;
                  return ListView.separated(
                    itemCount: projects.length,
                    separatorBuilder: (_, _) =>
                        const Divider(color: Colors.white10, height: 1),
                    itemBuilder: (context, i) => ProjectTile(
                      project: projects[i],
                      onDelete: () => store.remove(projects[i].id),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
