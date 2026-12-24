import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/video_project.dart';
import 'storage/project_storage.dart';

/// Liste des projets, partagée par tous les écrans, et sauvegardée sur
/// l'appareil (Android, iOS, Windows) à chaque changement.
class ProjectStore extends ChangeNotifier {
  ProjectStore._() : _storage = ProjectStorage();

  static final ProjectStore instance = ProjectStore._();

  /// Pour les tests : un magasin à part, avec son propre stockage.
  @visibleForTesting
  ProjectStore.withStorage(this._storage);

  final ProjectStorage _storage;
  final List<VideoProject> _projects = [];
  final Map<String, Timer> _pending = {};

  /// Écritures en cours, l'une après l'autre : deux sauvegardes du même
  /// projet ne se marchent jamais dessus.
  Future<void> _writes = Future.value();

  Future<void> _save(VideoProject project) {
    final write = _writes.then((_) => _storage.save(project));
    // Une écriture ratée ne bloque pas les suivantes.
    _writes = write.catchError((Object _) {});
    return write;
  }

  /// Écrit tout de suite ce qui attendait et attend la fin des écritures.
  /// À appeler avant de fermer l'app.
  Future<void> flush() async {
    final waiting = _pending.keys.toList();
    for (final id in waiting) {
      _pending.remove(id)?.cancel();
      for (final p in _projects) {
        if (p.id == id) _save(p).ignore();
      }
    }
    await _writes;
  }

  List<VideoProject> get projects => List.unmodifiable(_projects);

  bool get isEmpty => _projects.isEmpty;

  /// Les projets survivent-ils à la fermeture de l'app ?
  bool get persistent => _storage.persistent;

  /// Charge les projets sauvegardés (au démarrage).
  Future<void> load() async {
    try {
      final saved = await _storage.loadAll();
      _projects
        ..clear()
        ..addAll(saved);
      notifyListeners();
    } catch (_) {
      // Sans sauvegarde lisible, l'app démarre avec une liste vide.
    }
  }

  /// Ajoute un projet. Sur téléphone, la vidéo est d'abord rangée dans le
  /// dossier de l'app pour ne pas être effacée avec le cache.
  Future<void> add(VideoProject project) async {
    if (project.path != null) {
      project.path = await _storage.keepVideo(project.path!, project.id);
    }
    _projects.insert(0, project);
    notifyListeners();
    await _save(project);
  }

  Future<void> remove(String id) async {
    final index = _projects.indexWhere((p) => p.id == id);
    if (index < 0) return;
    final project = _projects.removeAt(index);
    _pending.remove(id)?.cancel();
    notifyListeners();
    // Après une éventuelle sauvegarde en cours, sinon elle le recréerait.
    await _writes;
    await _storage.delete(project);
  }

  /// À appeler après chaque modification d'un projet (analyse, réglages,
  /// extraits cochés…). Les sauvegardes rapprochées sont regroupées.
  void changed(VideoProject project) {
    notifyListeners();
    _pending[project.id]?.cancel();
    _pending[project.id] = Timer(const Duration(milliseconds: 600), () {
      _pending.remove(project.id);
      _save(project).ignore();
    });
  }

  bool videoExists(VideoProject project) => _storage.videoExists(project);

  void setDuration(String id, Duration duration) {
    for (final p in _projects) {
      if (p.id == id && p.duration != duration) {
        p.duration = duration;
        changed(p);
        return;
      }
    }
  }
}
