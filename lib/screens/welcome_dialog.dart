import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../widgets/blur_popup.dart';

/// Présentation de l'app : à quoi elle sert et ce qu'on peut en faire.
/// Affichée au premier lancement, et à la demande dans les Paramètres.
Future<void> showWelcomeDialog(BuildContext context) => showBlurDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => const WelcomeDialog(),
);

class WelcomeDialog extends StatelessWidget {
  const WelcomeDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      title: const Row(
        children: [
          Image(
            image: AssetImage('assets/images/logo.png'),
            width: 46,
            height: 46,
          ),
          SizedBox(width: 10),
          Expanded(child: Text('Bienvenue dans AI Clip This')),
        ],
      ),
      content: const SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'L’app regarde tes longues vidéos à ta place, trouve les '
                'meilleurs moments et en fait des clips prêts à publier.',
                style: TextStyle(color: AppColors.ink),
              ),
              SizedBox(height: 18),
              _Point(
                icon: Icons.video_library_outlined,
                title: '1. Importe une vidéo',
                text: 'Partie de jeu vidéo, vlog, soirée… depuis ton appareil.',
              ),
              _Point(
                icon: Icons.search,
                title: '2. Lance l’analyse',
                text:
                    'Rapide : repère les rires, les réactions et l’action. '
                    'Complète : écoute aussi ce qui est dit et permet les '
                    'sous-titres.',
              ),
              _Point(
                icon: Icons.content_cut,
                title: '3. Choisis ton montage',
                text:
                    'Un seul grand moment, ou une compilation des meilleurs '
                    'extraits.',
              ),
              _Point(
                icon: Icons.movie_creation_outlined,
                title: '4. Exporte',
                text: 'Vertical pour TikTok, ou 1080p horizontal pour YouTube.',
              ),
              _Point(
                icon: Icons.lock_outline,
                title: 'Tout reste chez toi',
                text: 'Gratuit, et tes vidéos ne quittent pas ton appareil.',
              ),
              Text(
                'Bon à savoir : la première analyse complète télécharge un '
                'fichier d’environ 570 Mo. Fais-la plutôt en Wi-Fi.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('C’est parti'),
        ),
      ],
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.coralText, size: 24),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  text,
                  style: const TextStyle(
                    color: AppColors.inkSoft,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
