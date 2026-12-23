import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/video_project.dart';
import '../screens/player_screen.dart';
import 'project_store.dart';

/// Ouvre le sélecteur de fichiers du système pour choisir une vidéo.
class VideoImportService {
  Future<VideoProject?> pickVideo() async {
    final PlatformFile? file = await FilePicker.pickFile(type: FileType.video);
    if (file == null) return null; // l'utilisateur a annulé

    final now = DateTime.now();
    final path = kIsWeb ? null : file.path;
    return VideoProject(
      id: now.microsecondsSinceEpoch.toString(),
      name: file.name,
      importedAt: now,
      path: path,
      // Sans chemin (web), on garde le contenu en mémoire.
      bytes: path == null ? await file.readAsBytes() : null,
    );
  }
}

/// Importe une vidéo, l'ajoute aux projets puis ouvre le lecteur.
Future<void> importAndOpenVideo(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final project = await VideoImportService().pickVideo();
    if (project == null) return;
    await ProjectStore.instance.add(project);
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PlayerScreen(project: project)),
    );
  } on PlatformException catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text('Import impossible : ${e.message ?? e.code}')),
    );
  }
}
