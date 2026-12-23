import '../../models/video_project.dart';
import 'project_storage_native.dart'
    if (dart.library.js_interop) 'project_storage_web.dart' as platform;

/// Sauvegarde des projets sur l'appareil.
abstract class ProjectStorage {
  factory ProjectStorage() => platform.createStorage();

  /// `false` dans le navigateur : la vidéo ne peut pas y être gardée.
  bool get persistent;

  Future<List<VideoProject>> loadAll();
  Future<void> save(VideoProject project);
  Future<void> delete(VideoProject project);

  /// Range la vidéo choisie dans le dossier de l'app si le système l'a mise
  /// dans un cache qu'il peut vider (Android, iOS). Retourne le chemin à
  /// garder.
  Future<String> keepVideo(String pickedPath, String projectId);

  /// La vidéo d'un projet est-elle encore là ?
  bool videoExists(VideoProject project);
}
