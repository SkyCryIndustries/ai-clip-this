import 'package:material_ui/material_ui.dart';

import '../services/project_store.dart';
import '../services/video_import_service.dart';
import '../theme/app_colors.dart';
import '../widgets/project_tile.dart';
import '../widgets/sky.dart';

/// Écran d'accueil.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.onSeeAllProjects});

  /// Ouvre l'onglet Projets.
  final VoidCallback? onSeeAllProjects;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        children: [
          SkyHeader(
            height: 138,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset('assets/images/logo.png', width: 58, height: 58),
                const SizedBox(width: 12),
                // Rétrécit sur un petit écran ou avec une grande police.
                const Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SkyTitle('AI CLIP THIS', size: 32),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              skyGutter(context),
              20,
              skyGutter(context),
              24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Transforme tes vidéos.',
                  style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Laisse notre IA trouver les meilleurs moments.',
                  style: TextStyle(color: AppColors.muted, fontSize: 14),
                ),
                const SizedBox(height: 30),
                SkyCard(
                  cut: 18,
                  padding: const EdgeInsets.all(25),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.video_library_outlined,
                        size: 55,
                        color: AppColors.coral,
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Prêt à créer ?',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 9),
                      const Text(
                        'Importe une vidéo pour commencer ton montage.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.inkSoft),
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () => importAndOpenVideo(context),
                          icon: const Icon(Icons.add),
                          label: const Text('Importer une vidéo'),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 30),
                const Text(
                  'Ton espace de création',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 15),
                const _Feature(
                  icon: Icons.auto_awesome,
                  title: 'Analyse intelligente',
                  description: 'Détection automatique des moments intéressants',
                ),
                const _Feature(
                  icon: Icons.content_cut,
                  title: 'Sélection des clips',
                  description:
                      'Choisis les meilleurs extraits proposés par l’IA',
                ),
                const _Feature(
                  icon: Icons.movie_creation_outlined,
                  title: 'Montage automatique',
                  description: 'Vertical pour TikTok ou 1080p pour YouTube',
                ),
                const SizedBox(height: 25),
                _RecentProjects(onSeeAll: onSeeAllProjects),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentProjects extends StatelessWidget {
  const _RecentProjects({this.onSeeAll});

  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final store = ProjectStore.instance;
    return SkyCard(
      padding: const EdgeInsets.all(18),
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final recent = store.projects.take(3).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'MES PROJETS',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                  if (store.projects.length > 3 && onSeeAll != null)
                    TextButton(
                      onPressed: onSeeAll,
                      child: const Text('Tout voir'),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (recent.isEmpty)
                const Text(
                  'Aucune vidéo pour le moment.',
                  style: TextStyle(color: AppColors.muted),
                )
              else
                for (final p in recent) ProjectTile(project: p),
            ],
          );
        },
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  const _Feature({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: SkyCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            SkyBadge(child: Icon(icon, color: AppColors.coralText, size: 25)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    description,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
