import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leggendo/canzoni/canzoni.dart';
import 'package:leggendo/content_repo.dart';
import 'package:leggendo/learn/learn_store.dart';
import 'package:leggendo/main.dart';
import 'package:leggendo/models.dart';
import 'package:leggendo/premium/premium.dart';
import 'package:leggendo/screens/book_screen.dart';
import 'package:leggendo/screens/canzoni_screen.dart';
import 'package:leggendo/screens/paywall_screen.dart';
import 'package:leggendo/screens/quiz_screen.dart';
import 'package:leggendo/screens/reader_screen.dart';
import 'package:leggendo/store.dart';
import 'package:leggendo/ui/art.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Affiche chaque écran en petit téléphone : tout débordement fait échouer.
void main() {
  late AppStore store;
  final repo = ContentRepo();
  final learn = LearnStore();
  final canzoni = CanzoniRepo();

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    store = AppStore();
    await Future.wait([
      store.load(),
      repo.load(),
      learn.load(),
      canzoni.load(),
    ]);
  });

  test('une illustration par livre, chanson, thème et scène', () {
    final paths = [
      for (final b in repo.books) ArtPath.book(b.id),
      for (final s in canzoni.songs) ArtPath.song(s.id),
      for (final t in {for (final x in repo.texts) ?x.theme}) ArtPath.theme(t),
      for (final h in [8, 14, 22]) ArtPath.sceneOfHour(h),
      ArtPath.scene('benvenuti'),
      ArtPath.scene('musica'),
    ];
    expect(paths.where((p) => !File(p).existsSync()), isEmpty);
  });

  Future<void> show(
    WidgetTester tester, {
    Widget? page,
    double scale = 1,
    Brightness dark = Brightness.light,
  }) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    tester.platformDispatcher.platformBrightnessTestValue = dark;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: store),
          Provider.value(value: repo),
          ChangeNotifierProvider(create: (_) => PremiumService()),
          ChangeNotifierProvider.value(value: learn),
          ChangeNotifierProvider.value(value: canzoni),
          Provider.value(value: Access(false, repo.texts)),
        ],
        child: page == null ? const LeggendoApp() : MaterialApp(home: page),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
  }

  Future<void> scrollAll(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  for (final scale in [1.0, 1.4]) {
    testWidgets('premier lancement puis onglets, texte ×$scale', (
      tester,
    ) async {
      store.update((s) => s.onboarded = false);
      await show(tester, scale: scale);
      expect(find.text('Benvenuti!'), findsOneWidget);
      await scrollAll(tester);

      store.update((s) => s.onboarded = true);
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(NavigationBar), findsOneWidget);
      await scrollAll(tester);
      final tabs = find.byType(NavigationDestination);
      for (var i = 1; i < tabs.evaluate().length; i++) {
        await tester.tap(tabs.at(i));
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('livre, chansons, Premium, texte ×$scale', (tester) async {
      for (final p in <Widget>[
        BookScreen(book: repo.books.first),
        const CanzoniScreen(),
        const PaywallScreen(),
      ]) {
        await show(tester, page: p, scale: scale, dark: Brightness.dark);
        await scrollAll(tester);
        await tester.pumpWidget(const SizedBox());
        // laisse expirer l'attente du store, absent ici
        await tester.pump(const Duration(seconds: 11));
      }
    });
  }

  testWidgets('quiz réussi : résultat et coriandoli', (tester) async {
    await show(
      tester,
      page: QuizScreen(
        docKey: 'x',
        questions: [
          const Question('Uno?', ['sì', 'no'], 0, null),
        ],
      ),
    );
    await tester.tap(find.text('sì'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Voir le résultat'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('1 / 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3)); // la pluie se retire seule
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('quiz : la bonne réponse change de place', (tester) async {
    final firsts = <String>{};
    for (var seed = 0; seed < 8; seed++) {
      await show(
        tester,
        page: QuizScreen(
          key: ValueKey(seed),
          docKey: 'x',
          random: Random(seed),
          questions: const [
            Question('Uno?', ['giusto', 'b', 'c'], 0, null),
          ],
        ),
      );
      final y = {
        for (final o in ['giusto', 'b', 'c'])
          o: tester.getTopLeft(find.text(o)).dy,
      };
      firsts.add(y.entries.reduce((a, b) => a.value < b.value ? a : b).key);
      await tester.tap(find.text('giusto'));
      await tester.pump();
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.cancel), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
    expect(firsts.length, greaterThan(1));
  });

  testWidgets('« Riprendi » retrouve la phrase dans un long chapitre', (
    tester,
  ) async {
    final book = repo.books.firstWhere((b) => b.id == 'mattia-pascal');
    late ReadingDoc doc;
    await tester.runAsync(() async {
      for (final c in book.chapters) {
        final d = await repo.chapter(book, c);
        if (c == book.chapters.first ||
            d.paragraphs.length > doc.paragraphs.length) {
          doc = d;
        }
      }
    });
    expect(doc.paragraphs.length, greaterThan(60));
    for (final part in [0.1, 0.3, 0.6, 0.9, 0.99]) {
      final target = doc.sentences[(doc.sentences.length * part).round()];
      store.progress.remove(doc.key);
      store.reachSentence(doc.key, target.index, doc.sentences.length);
      await show(tester, page: ReaderScreen(loader: (_) async => doc));
      for (var i = 0; i < 24; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final text = find.textContaining(target.display, findRichText: true);
      expect(text, findsWidgets, reason: 'phrase ${target.index}');
      final box = tester.getRect(text.first);
      expect(box.top < 720 && box.bottom > 0, isTrue, reason: '$box');
      // le saut ne compte pas comme de la lecture
      expect(store.progressOf(doc.key)!.sentence, target.index);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }
  });
}
