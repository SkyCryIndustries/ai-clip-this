import 'package:flutter/foundation.dart';

import '../models/video_project.dart';

/// Liste des projets, partagée par tous les écrans.
///
/// Pour l'instant elle reste en mémoire : elle se vide quand l'app se ferme.
/// La sauvegarde sur l'appareil viendra dans une étape suivante.
class ProjectStore extends ChangeNotifier {
  ProjectStore._();

  static final ProjectStore instance = ProjectStore._();

  final List<VideoProject> _projects = [];

  List<VideoProject> get projects => List.unmodifiable(_projects);

  bool get isEmpty => _projects.isEmpty;

  void add(VideoProject project) {
    _projects.insert(0, project);
    notifyListeners();
  }

  void remove(String id) {
    _projects.removeWhere((p) => p.id == id);
    notifyListeners();
  }

  void setDuration(String id, Duration duration) {
    for (final p in _projects) {
      if (p.id == id && p.duration != duration) {
        p.duration = duration;
        notifyListeners();
        return;
      }
    }
  }
}
