import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai_clip_this/models/clip_length.dart';
import 'package:ai_clip_this/models/video_project.dart';
import 'package:ai_clip_this/screens/player_screen.dart';

void main() {
  testWidgets('format court / long : les bonnes durées', (tester) async {
    tester.view.physicalSize = const Size(500, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final project = VideoProject(
        id: 'x', name: 'partie.mp4', importedAt: DateTime(2026), path: '/x.mp4');
    await tester.pumpWidget(
        MaterialApp(theme: ThemeData.dark(), home: PlayerScreen(project: project)));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('1–2 min'), findsOneWidget);
    expect(find.text('20–30 min'), findsNothing);

    await tester.tap(find.text('Format long'));
    await tester.pump(const Duration(seconds: 1));
    expect(project.clipLength, ClipLength.long);
    expect(find.text('1–2 min'), findsNothing);
    await tester.tap(find.text('20–30 min'));
    await tester.pump(const Duration(seconds: 1));
    expect(project.clipLength, ClipLength.extraLong);

    await tester.tap(find.text('Format court'));
    await tester.pump(const Duration(seconds: 1));
    expect(project.clipLength, ClipLength.short);
  });
}
