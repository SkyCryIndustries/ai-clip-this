import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'screens/projects_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/update_dialog.dart';
import 'services/project_store.dart';
import 'services/update/app_version.dart';
import 'services/update/update_service.dart';
import 'theme/app_colors.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Les projets sauvegardés sont là dès l'ouverture.
  await ProjectStore.instance.load();
  runApp(const ClipThisApp());
}

class ClipThisApp extends StatelessWidget {
  const ClipThisApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'AI Clip This',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: AppColors.background,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.primary,
          secondary: AppColors.accent,
          // Boutons sélectionnés (choix du mode, de la longueur…).
          secondaryContainer: AppColors.heroStart,
          onSecondaryContainer: Colors.white,
        ),
      ),
      home: const MainShell(),
    );
  }
}

/// Structure principale : les trois onglets et la barre de navigation.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  void _select(int index) => setState(() => _index = index);

  @override
  void initState() {
    super.initState();
    // Vérifie discrètement s'il y a une nouvelle version, quelques
    // secondes après le démarrage.
    if (UpdateService().supported) {
      Future<void>.delayed(const Duration(seconds: 3), _checkForUpdate);
    }
  }

  Future<void> _checkForUpdate() async {
    final updates = UpdateService();
    final result = await updates.check();
    if (!mounted || result is! UpdateAvailable) return;
    pendingUpdate.value = result.update;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showMaterialBanner(MaterialBanner(
      backgroundColor: AppColors.heroStart,
      leading: const Icon(Icons.system_update_alt, color: AppColors.accentLight),
      content: Text(
        'Nouvelle version disponible (version ${versionName(result.update.build)}).',
        style: const TextStyle(color: Colors.white),
      ),
      actions: [
        TextButton(
          onPressed: messenger.hideCurrentMaterialBanner,
          child: const Text('Plus tard'),
        ),
        FilledButton(
          onPressed: () {
            messenger.hideCurrentMaterialBanner();
            // Un clic : téléchargement, installation, redémarrage.
            installUpdateWithDialog(context, result.update);
          },
          child: const Text('Mettre à jour'),
        ),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          HomeScreen(onSeeAllProjects: () => _select(1)),
          const ProjectsScreen(),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        onTap: _select,
        backgroundColor: AppColors.navBar,
        selectedItemColor: AppColors.accent,
        unselectedItemColor: Colors.white54,
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined), label: 'Accueil'),
          BottomNavigationBarItem(
              icon: Icon(Icons.video_library_outlined), label: 'Projets'),
          BottomNavigationBarItem(
              icon: Icon(Icons.settings_outlined), label: 'Paramètres'),
        ],
      ),
    );
  }
}
