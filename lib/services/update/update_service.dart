import 'package:flutter/foundation.dart' show ValueNotifier;

import 'update_service_native.dart'
    if (dart.library.js_interop) 'update_service_web.dart' as platform;

/// Une version disponible sur GitHub.
class AvailableUpdate {
  const AvailableUpdate({
    required this.build,
    required this.windowsZip,
    required this.androidApk,
    required this.pageUrl,
    this.expectedSha256,
    this.expectedSize,
  });

  final int build;
  final String? windowsZip;
  final String? androidApk;
  final String pageUrl;

  /// Empreinte attendue du fichier pour cet appareil : le téléchargement
  /// est vérifié avant l'installation.
  final String? expectedSha256;

  /// Taille attendue du fichier (pour reprendre un téléchargement coupé).
  final int? expectedSize;
}

/// Ce que la vérification a donné.
sealed class UpdateCheck {
  const UpdateCheck();
}

class UpToDate extends UpdateCheck {
  const UpToDate();
}

class UpdateAvailable extends UpdateCheck {
  const UpdateAvailable(this.update);
  final AvailableUpdate update;
}

class UpdateUnavailable extends UpdateCheck {
  const UpdateUnavailable(this.reason);
  final String reason;
}

/// Mise à jour trouvée au démarrage : l'écran Paramètres l'affiche tout
/// de suite, sans revérifier.
final ValueNotifier<AvailableUpdate?> pendingUpdate = ValueNotifier(null);

abstract class UpdateService {
  factory UpdateService() => platform.createUpdateService();

  /// `false` dans le navigateur : la version web se met à jour toute seule.
  bool get supported;

  /// Texte du bouton d'installation (« Installer et redémarrer »…).
  String get installLabel;

  Future<UpdateCheck> check();

  /// Journal de la dernière mise à jour si elle a échoué, sinon `null`.
  Future<String?> lastUpdateProblem();

  /// Supprime les fichiers de mise à jour qui ne servent plus (versions
  /// déjà installées ou dépassées). Appelé au démarrage.
  Future<void> cleanup();

  /// Télécharge et installe. Sur Windows, l'app se ferme puis redémarre
  /// sur la nouvelle version. [onProgress] : de 0 à 1.
  Future<void> install(
    AvailableUpdate update, {
    void Function(double progress, String message)? onProgress,
  });
}
