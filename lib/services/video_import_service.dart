import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/video_project.dart';
import '../screens/player_screen.dart';
import 'project_store.dart';

/// Ouvre le sélecteur de vidéos du système (galerie / fichiers).
///
/// Sur Android 13+ c'est le sélecteur photo du système : aucune permission
/// de stockage n'est demandée. Fonctionne aussi sur iOS et sur le web.
class VideoImportService {
  VideoImportService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  Future<VideoProject?> pickVideo() async {
    final XFile? file = await _picker.pickVideo(source: ImageSource.gallery);
    if (file == null) return null; // l'utilisateur a annulé
    final now = DateTime.now();
    return VideoProject(
      id: now.microsecondsSinceEpoch.toString(),
      name: file.name,
      source: file.path,
      importedAt: now,
    );
  }
}

/// Importe une vidéo, l'ajoute aux projets puis ouvre le lecteur.
Future<void> importAndOpenVideo(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final project = await VideoImportService().pickVideo();
    if (project == null) return;
    ProjectStore.instance.add(project);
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
