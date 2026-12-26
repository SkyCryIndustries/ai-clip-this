import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:window_manager/window_manager.dart';

import 'screens/home_screen.dart';
import 'screens/projects_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/update_dialog.dart';
import 'screens/welcome_dialog.dart';
import 'services/background/background_work.dart';
import 'services/export/clip_exporter.dart' show cleanupExports;
import 'services/project_store.dart';
import 'services/update/app_version.dart';
import 'services/update/update_service.dart';
import 'services/quick_exit.dart';
import 'services/welcome_flag.dart';
import 'theme/app_colors.dart';
import 'theme/sky_theme.dart';
import 'widgets/blur_popup.dart';

/// Pour afficher une fenêtre de dialogue hors d'un écran (fermeture de la
/// fenêtre Windows pendant un travail).
final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await BackgroundWork.setup();
  if (!kIsWeb && Platform.isWindows) {
    // Windows : fermer la fenêtre pendant une analyse ou un export demande
    // confirmation (et propose de réduire pour continuer).
    await windowManager.ensureInitialized();
    await windowManager.setPreventClose(true);
    windowManager.addListener(_CloseGuard());
  }
  // Téléphone : l'app peut être arrêtée dès qu'on la quitte, on sauvegarde
  // tout de suite.
  AppLifecycleListener(onHide: ProjectStore.instance.flush);
  // Les projets sauvegardés sont là dès l'ouverture.
  await ProjectStore.instance.load();
  // Avant tout nouvel export : libère la place des anciens.
  await cleanupExports();
  final firstLaunch = !await WelcomeFlag.seen();
  runApp(ClipThisApp(firstLaunch: firstLaunch));
}

class ClipThisApp extends StatelessWidget {
  const ClipThisApp({super.key, this.firstLaunch = false});

  /// Premier lancement sur cet appareil : on présente l'app.
  final bool firstLaunch;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'AI Clip This',
      theme: skyTheme(),
      navigatorKey: navigatorKey,
      home: MainShell(firstLaunch: firstLaunch),
    );
  }
}

/// Structure principale : les trois onglets et la barre de navigation.
class MainShell extends StatefulWidget {
  const MainShell({super.key, this.firstLaunch = false});

  final bool firstLaunch;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  void _select(int index) => setState(() => _index = index);

  @override
  void initState() {
    super.initState();
    if (widget.firstLaunch) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await showWelcomeDialog(context);
        await WelcomeFlag.markSeen();
      });
    }
    // Vérifie discrètement s'il y a une nouvelle version, quelques
    // secondes après le démarrage.
    if (UpdateService().supported) {
      // Supprime les fichiers de mise à jour devenus inutiles.
      UpdateService().cleanup();
      Future<void>.delayed(const Duration(seconds: 3), _checkForUpdate);
    }
  }

  Future<void> _checkForUpdate() async {
    final updates = UpdateService();
    final result = await updates.check();
    if (!mounted || result is! UpdateAvailable) return;
    pendingUpdate.value = result.update;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showMaterialBanner(
      MaterialBanner(
        backgroundColor: AppColors.surface,
        leading: const Icon(Icons.system_update_alt, color: AppColors.blueText),
        content: Text(
          'Nouvelle version disponible (version ${versionName(result.update.build)}).',
          style: const TextStyle(color: AppColors.ink),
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion(
      value: skyOverlay,
      child: Scaffold(
        body: IndexedStack(
          index: _index,
          children: [
            HomeScreen(onSeeAllProjects: () => _select(1)),
            const ProjectsScreen(),
            const SettingsScreen(),
          ],
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.line, width: 1.5)),
          ),
          child: BottomNavigationBar(
            currentIndex: _index,
            onTap: _select,
            backgroundColor: Colors.transparent,
            elevation: 0,
            selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700),
            unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600),
            selectedItemColor: AppColors.coralText,
            unselectedItemColor: AppColors.muted,
            type: BottomNavigationBarType.fixed,
            items: const [
              BottomNavigationBarItem(
                icon: Icon(Icons.home_outlined),
                label: 'Accueil',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.video_library_outlined),
                label: 'Projets',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.settings_outlined),
                label: 'Paramètres',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Windows : la fenêtre ne se ferme pas d'un coup si un travail tourne.
class _CloseGuard with WindowListener {
  bool _closing = false;
  bool _asking = false;

  /// Sauvegarde ce qui doit l'être, puis ferme immédiatement.
  Future<void> _quit() async {
    if (_closing) return;
    _closing = true;
    // Presque toujours instantané ; sinon, on explique l'attente.
    final notice = Timer(const Duration(milliseconds: 250), () {
      final context = navigatorKey.currentContext;
      if (context == null) return;
      showBlurDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const PopScope(
          canPop: false,
          child: AlertDialog(
            content: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
                SizedBox(width: 18),
                Flexible(
                  child: Text('Sauvegarde en cours avant la fermeture…'),
                ),
              ],
            ),
          ),
        ),
      );
    });
    try {
      // Un disque bloqué ne doit pas empêcher de fermer.
      await ProjectStore.instance.flush().timeout(const Duration(seconds: 15));
    } catch (_) {}
    notice.cancel();
    quickExit();
  }

  @override
  Future<void> onWindowClose() async {
    if (_asking || _closing) return;
    final context = navigatorKey.currentContext;
    if (BackgroundWork.active == 0 || context == null) {
      await _quit();
      return;
    }
    _asking = true;
    final choice = await showBlurDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Un travail est en cours'),
        content: const Text(
          'Une analyse ou un export est en cours. Si tu fermes AI Clip This, '
          'il sera arrêté. Tu peux réduire la fenêtre : le travail continue '
          'en arrière-plan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'quit'),
            child: const Text('Arrêter et quitter'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'minimize'),
            child: const Text('Réduire et continuer'),
          ),
        ],
      ),
    );
    _asking = false;
    if (choice == 'quit') {
      await _quit();
    } else if (choice == 'minimize') {
      await windowManager.minimize();
    }
  }
}
