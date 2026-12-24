import 'package:flutter/foundation.dart';

import '../background/background_work.dart';
import 'app_version.dart';
import 'update_service.dart';

/// La mise à jour en cours, indépendante de la fenêtre qui l'affiche :
/// fermer la fenêtre ou changer de page ne l'arrête pas, et la rouvrir
/// montre où elle en est.
class UpdateJob extends ChangeNotifier {
  UpdateJob._();
  static final UpdateJob instance = UpdateJob._();

  AvailableUpdate? update;
  double progress = 0;
  String message = 'Préparation…';
  String? error;
  bool running = false;
  bool done = false;

  /// Lance (ou relance après une erreur) la mise à jour [u]. Ne fait rien
  /// si elle est déjà en cours.
  Future<void> start(AvailableUpdate u) async {
    if (running && update?.build == u.build) return;
    update = u;
    progress = 0;
    message = 'Recherche d’un fichier déjà téléchargé…';
    error = null;
    done = false;
    running = true;
    notifyListeners();
    final title = 'Mise à jour ${versionName(u.build)}';
    await BackgroundWork.begin(title);
    try {
      await UpdateService().install(u, onProgress: (p, m) {
        progress = p;
        message = m;
        notifyListeners();
        BackgroundWork.update(title, m);
      });
      done = true;
    } catch (e) {
      error = e.toString();
    } finally {
      running = false;
      notifyListeners();
      await BackgroundWork.end(error == null
          ? 'Mise à jour prête à installer'
          : 'La mise à jour a échoué');
    }
  }
}
