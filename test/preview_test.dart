import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'package:ai_clip_this/models/compilation.dart';
import 'package:ai_clip_this/screens/preview_dialog.dart';
import 'package:ai_clip_this/services/preview_timeline.dart';

/// Lecteur simulé : avance de 100 ms à chaque lecture de position.
class _FakePlayer extends VideoPlayerPlatform {
  final events = StreamController<VideoEvent>();
  Duration position = Duration.zero;
  bool playing = false;

  /// Secondes de la vidéo d'origine réellement jouées, dans l'ordre.
  final played = <int>[];
  final seeks = <int>[];

  /// Nombre de fois où l'ancienne position est encore annoncée après un saut.
  int staleReads = 0;
  int _stale = 0;
  Duration _old = Duration.zero;

  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    events.add(
      VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(minutes: 10),
        size: const Size(1920, 1080),
      ),
    );
    return 1;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => events.stream;
  @override
  Future<void> dispose(int playerId) async {}
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> play(int playerId) async => playing = true;
  @override
  Future<void> pause(int playerId) async => playing = false;
  @override
  Future<void> seekTo(int playerId, Duration to) async {
    _old = position;
    _stale = staleReads;
    position = to;
    seeks.add(to.inSeconds);
  }

  @override
  Future<Duration> getPosition(int playerId) async {
    if (_stale > 0) {
      _stale--;
      return _old;
    }
    if (playing) {
      position += const Duration(milliseconds: 100);
      if (played.isEmpty || played.last != position.inSeconds) {
        played.add(position.inSeconds);
      }
    }
    return position;
  }

  @override
  Widget buildView(int playerId) => const SizedBox();
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
}

ReelPart _part(int start, int end) => ReelPart(
  start: Duration(seconds: start),
  end: Duration(seconds: end),
  score: 50,
  reason: 'Rires',
);

void main() {
  test('temps de la compilation ↔ temps de la vidéo', () {
    final t = PreviewTimeline([_part(300, 310), _part(20, 25), _part(60, 70)]);
    expect(t.total, const Duration(seconds: 25));
    expect(t.startOf(2), const Duration(seconds: 15));
    expect(t.toSource(Duration.zero), (0, const Duration(seconds: 300)));
    expect(t.toSource(const Duration(seconds: 10)), (
      1,
      const Duration(seconds: 20),
    ));
    expect(t.toSource(const Duration(seconds: 17)), (
      2,
      const Duration(seconds: 62),
    ));
    expect(t.toSource(const Duration(seconds: 99)), (
      2,
      const Duration(seconds: 70),
    ));
    expect(
      t.toPreview(1, const Duration(seconds: 22)),
      const Duration(seconds: 12),
    );
  });

  // L'extrait d'ouverture est plus loin dans la vidéo que les suivants :
  // une ancienne position ferait croire que l'extrait suivant est fini.
  for (final stale in [0, 5]) {
    testWidgets('joue tous les extraits dans l’ordre (retard : $stale)', (
      tester,
    ) async {
      // Téléphone droit, puis couché.
      tester.view.physicalSize =
          stale == 0 ? const Size(360, 640) : const Size(740, 360);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final player = _FakePlayer()..staleReads = stale;
      VideoPlayerPlatform.instance = player;
      final controller = VideoPlayerController.networkUrl(
        Uri.parse('https://x/y.mp4'),
      );
      unawaited(controller.initialize());
      await tester.pump();
      expect(controller.value.isInitialized, isTrue);
      bool? export;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => export = await showCompilationPreview(
                context,
                controller: controller,
                parts: [_part(300, 303), _part(20, 23), _part(60, 63)],
              ),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('ouvrir'));
      for (var i = 0; i < 130; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(player.seeks, [300, 20, 60]);
      for (final s in [300, 301, 302, 20, 21, 22, 60, 61, 62]) {
        expect(player.played, contains(s));
      }
      expect(
        player.played.where(
          (s) =>
              ![300, 301, 302, 303, 20, 21, 22, 23, 60, 61, 62, 63].contains(s),
        ),
        isEmpty,
      );
      expect(player.playing, isFalse);
      expect(find.text('0:09 / 0:09'), findsOneWidget);

      // Revoir, puis passer à l'extrait suivant.
      await tester.tap(find.byTooltip('Revoir'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(player.seeks.last, 300);
      await tester.tap(find.byTooltip('Extrait suivant'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(player.seeks.last, 20);
      expect(find.textContaining('Extrait 2 / 3'), findsOneWidget);

      await tester.tap(find.text('Exporter'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(export, isTrue);
      expect(player.playing, isFalse);
      await tester.pumpWidget(const SizedBox());
      unawaited(controller.dispose());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
