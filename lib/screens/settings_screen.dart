import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Onglet « Paramètres » : pour l'instant, infos de l'app.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(22, 30, 22, 22),
        children: [
          const Text(
            'Paramètres',
            style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 18),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Column(
              children: [
                ListTile(
                  leading: Icon(Icons.phone_android, color: AppColors.accent),
                  title: Text('Traitement sur l’appareil'),
                  subtitle: Text(
                    'Tes vidéos ne quittent pas ton téléphone.',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ),
                Divider(color: Colors.white10, height: 1),
                ListTile(
                  leading: Icon(Icons.info_outline, color: AppColors.accent),
                  title: Text('Version'),
                  trailing:
                      Text('1.0.0', style: TextStyle(color: Colors.white54)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
