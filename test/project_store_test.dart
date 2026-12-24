import 'package:flutter_test/flutter_test.dart';

import 'package:ai_clip_this/models/clip_length.dart';
import 'package:ai_clip_this/models/video_project.dart';
import 'package:ai_clip_this/services/project_store.dart';
import 'package:ai_clip_this/services/storage/project_storage.dart';

/// Stockage lent, qui note l'ordre des écritures.
class _SlowStorage implements ProjectStorage {
  final log = <String>[];
  bool writing = false;
  bool fail = false;

  @override
  bool get persistent => true;
  @override
  Future<List<VideoProject>> loadAll() async => [];
  @override
  Future<void> save(VideoProject project) async {
    expect(writing, isFalse, reason: 'deux écritures en même temps');
    writing = true;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    writing = false;
    if (fail) throw Exception('disque plein');
    log.add('${project.id}:${project.clipLength.name}');
  }

  @override
  Future<void> delete(VideoProject project) async =>
      log.add('supprimé ${project.id}');
  @override
  Future<String> keepVideo(String pickedPath, String projectId) async =>
      pickedPath;
  @override
  bool videoExists(VideoProject project) => true;
}

void main() {
  VideoProject project(String id) =>
      VideoProject(id: id, name: '$id.mp4', importedAt: DateTime(2026));

  test('fermeture : les derniers changements sont écrits', () async {
    final storage = _SlowStorage();
    final store = ProjectStore.withStorage(storage);
    final a = project('a');
    final b = project('b');
    await store.add(a);
    await store.add(b);
    storage.log.clear();

    store.changed(a);
    store.changed(b);
    a.clipLength = ClipLength.extraLong;
    await store.flush();
    expect(storage.log, ['a:extraLong', 'b:short']);
    // Rien n'est écrit une seconde fois.
    await Future<void>.delayed(const Duration(milliseconds: 800));
    expect(storage.log, hasLength(2));
  });

  test('fermeture pendant une écriture : on attend sa fin', () async {
    final storage = _SlowStorage();
    final store = ProjectStore.withStorage(storage);
    store.add(project('a'));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await store.flush();
    expect(storage.log, ['a:short']);
  });

  test('disque plein : la fermeture n’est pas bloquée', () async {
    final storage = _SlowStorage();
    final store = ProjectStore.withStorage(storage);
    final a = project('a');
    await store.add(a);
    storage.fail = true;
    store.changed(a);
    await store.flush().timeout(const Duration(seconds: 2));
  });
}
