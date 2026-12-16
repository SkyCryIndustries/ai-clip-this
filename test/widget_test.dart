
import 'package:flutter_test/flutter_test.dart';
import 'package:ai_clip_this/main.dart';

void main() {
  testWidgets('AI Clip This displays its home screen',
        (WidgetTester tester) async {
            await tester.pumpWidget(const ClipThisApp());

                expect(find.text('AI CLIP THIS'), findsOneWidget);
                    expect(find.text('Transforme tes vidéos.'), findsOneWidget);
                        expect(find.text('Importer une vidéo'), findsOneWidget);
                          });
                          }
                          