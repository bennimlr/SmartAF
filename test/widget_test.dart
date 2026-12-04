import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartaf/models/pack.dart';
import 'package:smartaf/services/image_resolver.dart';
import 'package:smartaf/services/news_service.dart';
import 'package:smartaf/services/pack_store.dart';
import 'package:smartaf/ui/import_screen.dart';
import 'package:smartaf/ui/learn_screen.dart';
import 'package:smartaf/ui/theme.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('learn page shows today\'s lesson and categories; marking done persists', (tester) async {
    final store = PackStore();
    await tester.runAsync(store.load);
    await tester.pumpWidget(
      AppScope(
        store: store,
        news: NewsService(),
        images: ImageResolver(),
        child: const MaterialApp(home: LearnScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Kategorien'), findsOneWidget);
    expect(find.text('Geschichte'), findsOneWidget);
    expect(find.text('Wirtschaft & Finanzen'), findsOneWidget);

    final pack = store.packs.firstWhere((p) => p.id == 'das-20-jahrhundert');
    await tester.runAsync(() => store.setDone(pack, pack.lessons.first, true));
    final reloaded = PackStore();
    await tester.runAsync(reloaded.load);
    expect(reloaded.isDone(pack, pack.lessons.first), isTrue);
  });

  testWidgets('import screen rejects garbage with a readable message', (tester) async {
    final store = PackStore();
    await tester.runAsync(store.load);
    await tester.pumpWidget(MaterialApp(home: ImportScreen(store: store)));
    await tester.enterText(find.byType(TextField), 'kein json');
    await tester.tap(find.text('Prüfen'));
    await tester.pump();
    expect(find.textContaining('kein gültiges JSON'), findsOneWidget);
    expect(PackFormatException('x').toString(), 'x');
  });
}
