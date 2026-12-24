import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai_clip_this/main.dart';
import 'package:ai_clip_this/models/video_format.dart';
import 'package:ai_clip_this/models/video_project.dart';
import 'package:ai_clip_this/screens/export_sheet.dart';
import 'package:ai_clip_this/services/export/clip_exporter.dart';
import 'package:ai_clip_this/services/export_command.dart';

void main() {
  void phone(WidgetTester tester) {
    // Petit téléphone : tout doit tenir ou défiler, sans débordement.
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('premier lancement : présentation, puis accueil', (tester) async {
    phone(tester);
    await tester.pumpWidget(const ClipThisApp(firstLaunch: true));
    await tester.pumpAndSettle();
    expect(find.text('Bienvenue dans AI Clip This'), findsOneWidget);
    // Fond flouté derrière la fenêtre.
    expect(find.byType(BackdropFilter), findsOneWidget);
    await tester.tap(find.text('C’est parti'));
    await tester.pumpAndSettle();
    expect(find.text('Bienvenue dans AI Clip This'), findsNothing);
    expect(find.text('AI CLIP THIS'), findsOneWidget);
  });

  testWidgets('lancements suivants : pas de présentation', (tester) async {
    await tester.pumpWidget(const ClipThisApp());
    await tester.pumpAndSettle();
    expect(find.text('Bienvenue dans AI Clip This'), findsNothing);
  });

  testWidgets('export : le format change le cadrage et le nom', (tester) async {
    phone(tester);
    final project = VideoProject(
        id: 'x', name: 'partie.mp4', importedAt: DateTime(2026));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: ExportSheet(
            title: 'Exporter le clip',
            detail: '1:00 → 2:00',
            project: project,
            sourceAspectRatio: 16 / 9,
            request: (format, frame, subtitles) => ExportRequest(
              project: project,
              parts: const [
                TimeRange(Duration(minutes: 1), Duration(minutes: 2)),
              ],
              frame: frame,
              subtitles: subtitles,
              format: format,
            ),
          ),
        ),
      ),
    ));
    expect(find.text('Cadrage'), findsOneWidget);
    expect(find.text('partie_1m00s'), findsOneWidget);
    await tester.tap(find.text('YouTube'));
    await tester.pumpAndSettle();
    // Clavier ouvert : la fenêtre défile au lieu de déborder.
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    // Source déjà en 16:9 : pas de cadrage à choisir.
    expect(find.text('Cadrage'), findsNothing);
    expect(find.text('partie_1m00s_youtube'), findsOneWidget);
    expect(project.videoFormat, VideoFormat.landscape);
  });
}
