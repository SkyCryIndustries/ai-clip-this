import 'dart:io';

import 'package:path_provider/path_provider.dart';

enum GpuStatus { unsupported, enabled, disabledByUser, disabledAfterCrash }

/// Carte graphique pour Whisper (Android, Vulkan).
///
/// Certaines puces graphiques gèrent mal ces calculs et peuvent faire
/// planter l'app. Garde-fou : un fichier « essai » est écrit avant de
/// charger le modèle sur la carte graphique, puis effacé quand une
/// transcription a réussi. S'il est encore là au lancement suivant, c'est
/// que l'app a planté : la carte graphique est alors coupée et l'app
/// repasse sur le processeur, sans rien demander.
class GpuPolicy {
  static bool get _supported => Platform.isAndroid;

  static Future<File> _file(String name) async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}gpu_$name');
  }

  static Future<GpuStatus> status() async {
    if (!_supported) return GpuStatus.unsupported;
    if ((await _file('trial')).existsSync()) {
      // L'essai précédent n'a jamais fini : plantage.
      await (await _file('trial')).delete();
      await (await _file('crashed')).writeAsString('1');
    }
    if ((await _file('crashed')).existsSync()) {
      return GpuStatus.disabledAfterCrash;
    }
    if ((await _file('off')).existsSync()) return GpuStatus.disabledByUser;
    return GpuStatus.enabled;
  }

  static Future<bool> shouldUseGpu() async =>
      await status() == GpuStatus.enabled;

  static Future<void> beginTrial() async {
    if (_supported) await (await _file('trial')).writeAsString('1');
  }

  static Future<void> trialSucceeded() async {
    final trial = await _file('trial');
    if (trial.existsSync()) await trial.delete();
  }

  /// Réglage manuel (Paramètres). Réactiver efface aussi un plantage passé.
  static Future<void> setEnabled(bool enabled) async {
    final off = await _file('off');
    final crashed = await _file('crashed');
    if (enabled) {
      if (off.existsSync()) await off.delete();
      if (crashed.existsSync()) await crashed.delete();
    } else {
      await off.writeAsString('1');
    }
  }
}
