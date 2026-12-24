import 'package:material_ui/material_ui.dart';

import '../services/project_store.dart';
import '../services/video_import_service.dart';
import '../theme/app_colors.dart';
import '../widgets/project_tile.dart';

/// Écran d'accueil.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.onSeeAllProjects});

  /// Ouvre l'onglet Projets.
  final VoidCallback? onSeeAllProjects;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 15),
            const Row(
              children: [
                Icon(Icons.auto_awesome, color: AppColors.accent, size: 32),
                SizedBox(width: 10),
                // Rétrécit sur un petit écran ou avec une grande police.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'AI CLIP THIS',
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 35),
            const Text(
              'Transforme tes vidéos.',
              style: TextStyle(fontSize: 27, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Laisse notre IA trouver les meilleurs moments.',
              style: TextStyle(color: Colors.white60, fontSize: 14),
            ),
            const SizedBox(height: 30),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(25),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: const LinearGradient(
                  colors: [AppColors.heroStart, AppColors.heroEnd],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                children: [
                  const Icon(Icons.video_library_outlined,
                      size: 55, color: AppColors.accentLight),
                  const SizedBox(height: 18),
                  const Text(
                    'Prêt à créer ?',
                    style:
                        TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 9),
                  const Text(
                    'Importe une vidéo pour commencer ton montage.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () => importAndOpenVideo(context),
                      icon: const Icon(Icons.add),
                      label: const Text('Importer une vidéo'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.button,
                        foregroundColor: Colors.white,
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
              description: 'Choisis les meilleurs extraits proposés par l’IA',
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
    );
  }
}

class _RecentProjects extends StatelessWidget {
  const _RecentProjects({this.onSeeAll});

  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final store = ProjectStore.instance;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
      ),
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
                          fontWeight: FontWeight.bold, letterSpacing: 1),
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
                  style: TextStyle(color: Colors.white54),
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
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppColors.accent, size: 29),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 5),
                  Text(description,
                      style:
                          const TextStyle(color: Colors.white60, fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
