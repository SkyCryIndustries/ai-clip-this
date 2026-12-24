import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// Garde l'app au travail quand elle n'est plus à l'écran.
///
/// Android : un « service de premier plan » (notification « Analyse en
/// cours… ») empêche le système de mettre l'app en pause ou de l'arrêter,
/// même écran éteint. Windows : rien à faire, une fenêtre réduite continue
/// de travailler (la fermeture pendant un travail est gérée dans main.dart).
class BackgroundWork {
  static int _active = 0;
  static bool _ready = false;

  /// Travaux en cours (analyse, export…).
  static int get active => _active;

  static bool get _android => Platform.isAndroid;

  static Future<void> setup() async {
    if (!_android || _ready) return;
    FlutterForegroundTask.initCommunicationPort();
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'travaux',
        channelName: 'Analyses et exports',
        channelDescription:
            'Affichée pendant qu’une analyse ou un export continue en '
            'arrière-plan.',
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: false,
        // Le processeur reste éveillé, écran éteint compris.
        allowWakeLock: true,
        allowWifiLock: false,
      ),
    );
    WidgetsBinding.instance.addObserver(_Lifecycle());
    _ready = true;
  }

  static Future<void> begin(String title) async {
    _active++;
    if (!_android) return;
    await setup();
    // Android 13+ : la notification a besoin d'une autorisation.
    if (await FlutterForegroundTask.checkNotificationPermission() !=
        NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }
    if (await FlutterForegroundTask.isRunningService) {
      await update(title, 'Démarrage…');
      return;
    }
    await FlutterForegroundTask.startService(
      serviceId: 4242,
      serviceTypes: const [ForegroundServiceTypes.dataSync],
      notificationTitle: title,
      notificationText: 'Démarrage…',
      callback: _startCallback,
    );
  }

  static DateTime _lastUpdate = DateTime(0);

  static Future<void> update(String title, String text) async {
    if (!_android) return;
    // Pas plus de 2 mises à jour par seconde (économie de batterie).
    final now = DateTime.now();
    if (now.difference(_lastUpdate) < const Duration(milliseconds: 500)) {
      return;
    }
    _lastUpdate = now;
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.updateService(
        notificationTitle: title,
        notificationText: text,
      );
    }
  }

  static Future<void> end(String doneMessage) async {
    if (_active > 0) _active--;
    if (!_android || _active > 0) return;
    if (!await FlutterForegroundTask.isRunningService) return;
    if (_Lifecycle.inForeground) {
      await FlutterForegroundTask.stopService();
    } else {
      // App en arrière-plan : la notification annonce la fin ; elle
      // disparaît quand on revient dans l'app.
      _lastUpdate = DateTime(0);
      await FlutterForegroundTask.updateService(
        notificationTitle: 'AI Clip This',
        notificationText: doneMessage,
      );
    }
  }
}

class _Lifecycle with WidgetsBindingObserver {
  static bool inForeground = true;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    inForeground = state == AppLifecycleState.resumed;
    if (inForeground && BackgroundWork.active == 0) {
      FlutterForegroundTask.stopService();
    }
  }
}

// Le service n'a rien à calculer lui-même : il garde seulement l'app en vie
// pendant que l'analyse tourne.
@pragma('vm:entry-point')
void _startCallback() {
  FlutterForegroundTask.setTaskHandler(_KeepAlive());
}

class _KeepAlive extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}

  @override
  void onNotificationPressed() => FlutterForegroundTask.launchApp();
}
