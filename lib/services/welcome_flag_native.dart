import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Retient si la présentation de l'app a déjà été vue sur cet appareil.
class WelcomeFlag {
  static Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}welcome_seen');
  }

  /// En cas de doute (stockage illisible), on ne dérange pas.
  static Future<bool> seen() async {
    try {
      return (await _file()).existsSync();
    } catch (_) {
      return true;
    }
  }

  static Future<void> markSeen() async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString('1');
    } catch (_) {}
  }
}
