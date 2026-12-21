import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'screens/projects_screen.dart';
import 'screens/settings_screen.dart';
import 'theme/app_colors.dart';

void main() {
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
