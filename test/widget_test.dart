import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ai_clip_this/main.dart';

void main() {
  testWidgets('AI Clip This displays its home screen',
      (WidgetTester tester) async {
    await tester.pumpWidget(const ClipThisApp());

    expect(find.text('AI CLIP THIS'), findsOneWidget);
    expect(find.text('Transforme tes vidéos.'), findsOneWidget);
    expect(find.text('Importer une vidéo'), findsOneWidget);
    expect(find.text('Aucune vidéo pour le moment.'), findsOneWidget);
  });

  testWidgets('Bottom bar opens the Projects and Settings tabs',
      (WidgetTester tester) async {
    await tester.pumpWidget(const ClipThisApp());

    await tester.tap(_navItem('Projets'));
    await tester.pumpAndSettle();
    expect(find.text('Aucun projet pour l’instant.'), findsOneWidget);

    await tester.tap(_navItem('Paramètres'));
    await tester.pumpAndSettle();
    expect(find.text('Traitement sur l’appareil'), findsOneWidget);
  });
}

Finder _navItem(String label) => find.descendant(
      of: find.byType(BottomNavigationBar),
      matching: find.text(label),
    );
