import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../models/video_project.dart';
import 'project_codec.dart';
import 'project_storage.dart';

ProjectStorage createStorage() => _FileStorage();

/// Un fichier JSON par projet dans le dossier de l'app. Les analyses
/// (transcription, volume, mouvement, plans) y sont gardées : rouvrir un
/// projet ne refait aucun calcul.
class _FileStorage implements ProjectStorage {
  Directory? _root;

  Future<Directory> _dir(String name) async {
    _root ??= await getApplicationSupportDirectory();
    return Directory('${_root!.path}${Platform.pathSeparator}$name')
      ..createSync(recursive: true);
  }

  Future<File> _file(String id) async =>
      File('${(await _dir('projects')).path}${Platform.pathSeparator}$id.json');

  @override
  bool get persistent => true;

  @override
  Future<List<VideoProject>> loadAll() async {
    final dir = await _dir('projects');
    final result = <VideoProject>[];
    for (final f in dir.listSync().whereType<File>()) {
      if (!f.path.endsWith('.json')) continue;
      try {
        final p = decodeProject(
            jsonDecode(await f.readAsString()) as Map<String, dynamic>);
        if (p != null) result.add(p);
      } catch (_) {
        // Fichier abîmé : ignoré, les autres projets restent lisibles.
      }
    }
    result.sort((a, b) => b.importedAt.compareTo(a.importedAt));
    return result;
  }

  @override
  Future<void> save(VideoProject project) async {
    final file = await _file(project.id);
    // Écrit à côté puis remplace : un arrêt brutal ne laisse jamais de
    // fichier à moitié écrit.
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(encodeProject(project)), flush: true);
    await temp.rename(file.path);
  }

  @override
  Future<void> delete(VideoProject project) async {
    final file = await _file(project.id);
    if (file.existsSync()) await file.delete();
    // La copie de la vidéo faite par l'app est supprimée aussi ; l'original
    // de l'utilisateur, lui, n'est jamais touché.
    final path = project.path;
    if (path != null && path.startsWith((await _dir('videos')).path)) {
      final video = File(path);
      if (video.existsSync()) await video.delete();
    }
  }

  @override
  Future<String> keepVideo(String pickedPath, String projectId) async {
    // Windows, macOS : le chemin est celui du fichier d'origine, on le garde.
    if (!Platform.isAndroid && !Platform.isIOS) return pickedPath;
    // Android, iOS : le sélecteur a mis une copie dans un cache que le
    // système peut vider. On la déplace dans le dossier de l'app (instantané :
    // même stockage, rien n'est recopié).
    final source = File(pickedPath);
    final ext = pickedPath.contains('.') ? pickedPath.split('.').last : 'mp4';
    final target =
        '${(await _dir('videos')).path}${Platform.pathSeparator}$projectId.$ext';
    try {
      await source.rename(target);
    } on FileSystemException {
      await source.copy(target);
      try {
        await source.delete();
      } catch (_) {}
    }
    return target;
  }

  @override
  bool videoExists(VideoProject project) =>
      project.path != null && File(project.path!).existsSync();
}
