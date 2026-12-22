import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leggendo/learn/learn_store.dart';
import 'package:leggendo/premium/premium.dart';
import 'package:leggendo/learn/srs.dart';
import 'package:leggendo/learn/vocab.dart';
import 'package:leggendo/screens/flashcard_session_screen.dart';
import 'package:leggendo/screens/learn_screen.dart';
import 'package:leggendo/store.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// decks.json lu depuis le disque (pas besoin de l'asset dans pubspec).
DeckLibrary diskLibrary() => DeckLibrary.fromJson(
  jsonDecode(File('assets/learn/decks.json').readAsStringSync())
      as Map<String, dynamic>,
);

DeckLibrary smallLibrary(int n) {
  final cards = {
    for (var i = 0; i < n; i++)
      'w$i': VocabCard(
        id: 'w$i',
        it: 'parola$i',
        fr: 'mot $i',
        ex: 'Questa è la parola$i nel testo.',
        exFr: 'Voici le mot $i dans le texte.',
        pos: 'n',
      ),
  };
  return DeckLibrary(cards, [
    Deck(
      id: 'essenziali_A1',
      kind: DeckKind.level,
      level: 'A1',
      title: 'Essenziali A1',
      cardIds: cards.keys.toList(),
    ),
  ]);
}

void main() {
  const sched = Scheduler();
  final t0 = DateTime(2026, 3, 10, 9);

  group('planificateur', () {
    test('apprentissage : étapes en minutes puis premier intervalle', () {
      var s = CardState();
      s = sched.next(s, Rating.good, t0);
      expect(s.phase, CardPhase.learning);
      expect(s.due, t0.add(const Duration(minutes: 10)));
      s = sched.next(s, Rating.good, t0.add(const Duration(minutes: 10)));
      expect(s.phase, CardPhase.review);
      expect(s.interval, 1);
      // Encore pendant l'apprentissage : retour à 1 min
      final a = sched.next(CardState(), Rating.again, t0);
      expect(a.due, t0.add(const Duration(minutes: 1)));
      // Facile d'emblée : 4 jours
      expect(sched.next(CardState(), Rating.easy, t0).interval, 4);
    });

    test('intervalles croissants avec « Bien »', () {
      var s = CardState(phase: CardPhase.review, interval: 1, due: t0);
      var now = t0;
      final seen = <int>[];
      for (var i = 0; i < 6; i++) {
        s = sched.next(s, Rating.good, now);
        seen.add(s.interval);
        now = s.due;
      }
      for (var i = 1; i < seen.length; i++) {
        expect(seen[i], greaterThan(seen[i - 1]), reason: '$seen');
      }
      expect(seen.last, greaterThan(60));
    });

    test('Difficile < Bien < Facile, la facilité évolue', () {
      final s = CardState(phase: CardPhase.review, interval: 10, due: t0);
      final p = sched.preview(s, t0);
      expect(p[Rating.again]!, lessThan(p[Rating.hard]!));
      expect(p[Rating.hard]!, lessThan(p[Rating.good]!));
      expect(p[Rating.good]!, lessThan(p[Rating.easy]!));
      expect(sched.next(s, Rating.hard, t0).ease, lessThan(s.ease));
      expect(sched.next(s, Rating.easy, t0).ease, greaterThan(s.ease));
      expect(sched.next(s, Rating.good, t0).ease, s.ease);
    });

    test('un échec ramène en réapprentissage avec un intervalle réduit', () {
      final s = CardState(
        phase: CardPhase.review,
        interval: 40,
        due: t0,
        reps: 6,
      );
      final f = sched.next(s, Rating.again, t0);
      expect(f.phase, CardPhase.relearning);
      expect(f.lapses, 1);
      expect(f.ease, closeTo(2.3, 1e-9));
      expect(f.due, t0.add(const Duration(minutes: 10)));
      expect(f.interval, 12); // 40 × 0,3
      final back = sched.next(f, Rating.good, f.due);
      expect(back.phase, CardPhase.review);
      expect(back.interval, 12);
      expect(back.interval, lessThan(s.interval));
    });

    test('facilité plancher à 1,3', () {
      var s = CardState(phase: CardPhase.review, interval: 5, due: t0);
      for (var i = 0; i < 20; i++) {
        s = sched.next(s, Rating.again, t0);
        s = sched.next(s, Rating.good, t0);
      }
      expect(s.ease, closeTo(Scheduler.minEase, 1e-9));
      expect(s.interval, greaterThanOrEqualTo(1));
    });

    test('révision en retard réussie : bonus', () {
      final s = CardState(phase: CardPhase.review, interval: 10, due: t0);
      final onTime = sched.next(s, Rating.good, t0).interval;
      final late = sched
          .next(s, Rating.good, t0.add(const Duration(days: 10)))
          .interval;
      expect(late, greaterThan(onTime));
    });

    test('format des délais', () {
      expect(formatDelay(const Duration(seconds: 20)), '< 1 min');
      expect(formatDelay(const Duration(minutes: 10)), '10 min');
      expect(formatDelay(const Duration(days: 4)), '4 j');
      expect(formatDelay(const Duration(days: 60)), '2 mois');
      expect(formatDelay(const Duration(days: 45)), '1,5 mois');
      expect(formatDelay(const Duration(days: 365)), '1 an');
    });

    test('sérialisation aller-retour', () {
      final s = sched.next(CardState(), Rating.good, t0);
      final r = CardState.fromJson(jsonDecode(jsonEncode(s.toJson())));
      expect(r.phase, s.phase);
      expect(r.step, s.step);
      expect(r.due, s.due);
      expect(r.ease, s.ease);
    });
  });

  group('file du jour', () {
    test('limite de nouvelles, dues seulement, apprentissage en tête', () {
      final ids = [for (var i = 0; i < 30; i++) 'c$i'];
      final states = <String, CardState>{
        'c0': CardState(
          phase: CardPhase.review,
          interval: 3,
          due: t0.subtract(const Duration(days: 2)),
        ),
        'c1': CardState(
          phase: CardPhase.review,
          interval: 3,
          due: t0.add(const Duration(days: 2)),
        ),
        'c2': CardState(
          phase: CardPhase.learning,
          due: t0.add(const Duration(minutes: 5)),
        ),
        'c3': CardState(
          phase: CardPhase.review,
          interval: 3,
          due: DateTime(2026, 3, 10, 22),
        ),
      };
      final q = buildDailyQueue(
        candidates: ids,
        states: states,
        now: t0,
        newLimit: 5,
      );
      final reviews = [
        for (final e in q)
          if (!e.isNew) e.id,
      ];
      final fresh = [
        for (final e in q)
          if (e.isNew) e.id,
      ];
      expect(fresh.length, 5);
      expect(fresh, ['c4', 'c5', 'c6', 'c7', 'c8']);
      expect(reviews, ['c2', 'c0', 'c3']); // c1 pas encore dû
      expect(q.first.id, 'c2');
    });

    test('nouvelles mêlées aux révisions, sans doublon', () {
      final states = {
        for (var i = 0; i < 10; i++)
          'r$i': CardState(phase: CardPhase.review, interval: 1, due: t0),
      };
      final q = buildDailyQueue(
        candidates: [...states.keys, 'n0', 'n1', 'r0', 'n0'],
        states: states,
        now: t0,
        newLimit: 10,
      );
      expect(q.length, 12);
      expect(q.map((e) => e.id).toSet().length, 12);
      // une nouvelle toutes les 5 révisions
      expect(q[5].isNew, isTrue);
      expect(q[11].isNew, isTrue);
      expect(
        buildDailyQueue(candidates: ['n0'], states: {}, now: t0, newLimit: 0),
        isEmpty,
      );
    });
  });

  group('réponses tolérantes', () {
    test('accents, article, casse, ponctuation, faute de frappe', () {
      expect(checkAnswer('perché', ['perché']), AnswerMatch.exact);
      expect(checkAnswer('  Perché ? ', ['perché']), AnswerMatch.exact);
      expect(checkAnswer('perche', ['perché']), AnswerMatch.accents);
      expect(checkAnswer('perchè', ['perché']), AnswerMatch.accents);
      expect(checkAnswer('città', ['citta']), AnswerMatch.accents);
      expect(checkAnswer('la casa', ['casa']), AnswerMatch.exact);
      expect(checkAnswer('casa', ["la casa"]), AnswerMatch.exact);
      expect(checkAnswer('l’acqua', ['acqua']), AnswerMatch.exact);
      expect(checkAnswer('fromagio', ['formaggio']), AnswerMatch.wrong);
      expect(checkAnswer('formagio', ['formaggio']), AnswerMatch.typo);
      expect(checkAnswer('cane', ['casa']), AnswerMatch.wrong);
      expect(checkAnswer('', ['casa']), AnswerMatch.wrong);
      expect(checkAnswer('vado', ['andare', 'vado']), AnswerMatch.exact);
      expect(AnswerMatch.typo.accepted, isTrue);
      expect(AnswerMatch.wrong.accepted, isFalse);
    });

    test('phrase à trous : forme repérée comme mot entier', () {
      const c = VocabCard(
        id: 'x',
        it: 'gatto',
        fr: 'chat',
        form: 'gatti',
        ex: 'I gattini guardano i gatti.',
      );
      final (before, word, after) = c.cloze!;
      expect(before, 'I gattini guardano i ');
      expect(word, 'gatti');
      expect(after, '.');
      expect(
        const VocabCard(id: 'y', it: 'casa', fr: 'maison', ex: 'Ciao.').cloze,
        isNull,
      );
    });
  });

  group('decks.json', () {
    final file = File('assets/learn/decks.json');

    test('fichier compact et bien formé', () {
      expect(file.existsSync(), isTrue, reason: 'lancer tool/build_decks.py');
      expect(file.lengthSync(), lessThan(3 * 1024 * 1024));
      final lib = diskLibrary();
      // « Primi passi » est écrit à la main : vérifié dans lot2_test.dart
      final levels = lib.decks
          .where((d) => d.kind == DeckKind.level && d.level != null)
          .toList();
      expect(
        [for (final d in levels) d.level],
        ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'],
      );
      for (final d in levels) {
        expect(d.cardIds.length, inInclusiveRange(150, 300), reason: d.id);
      }
      final themes = lib.decks.where((d) => d.kind == DeckKind.theme).toList();
      expect(themes.length, greaterThanOrEqualTo(10));
      expect(themes.map((d) => d.theme), contains('cucina'));
      // essentiels dédoublonnés entre niveaux
      final all = [for (final d in levels) ...d.cardIds];
      expect(all.toSet().length, all.length);
      for (final d in lib.decks) {
        expect(d.cardIds.toSet().length, d.cardIds.length, reason: d.id);
        for (final id in d.cardIds) {
          final c = lib.cards[id];
          expect(c, isNotNull, reason: id);
          expect(c!.it, isNotEmpty);
          expect(c.fr, isNotEmpty);
          expect(c.ex, isNotNull);
          expect(c.exFr, isNotNull);
        }
      }
      // seules les cartes écrites à la main n'ont pas de texte source
      final handmade = lib.cards.values.where((c) => c.textId == null);
      expect(handmade.length, lessThan(130));
      // les formes de la phrase d'exemple se retrouvent pour la phrase à trous
      final withCloze = lib.cards.values.where((c) => c.cloze != null).length;
      expect(withCloze / lib.cards.length, greaterThan(0.95));
      // ni mots-outils ni noms propres en tête de A1
      final a1 = levels.first.cardIds.take(50).map((id) => lib.cards[id]!.it);
      for (final w in ['il', 'di', 'che', 'e', 'non', 'Roma', 'Marco']) {
        expect(a1, isNot(contains(w)));
      }
    });

    test('textes source présents dans le catalogue', () {
      final texts = Directory('assets/content/texts');
      if (!texts.existsSync()) return; // catalogue non synchronisé
      final lib = diskLibrary();
      final ids = {for (final c in lib.cards.values) ?c.textId};
      for (final id in ids) {
        expect(File('${texts.path}/$id.json').existsSync(), isTrue, reason: id);
      }
    });
  });

  group('LearnStore', () {
    late DateTime now;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      now = t0;
    });

    Future<LearnStore> make(DeckLibrary lib) async {
      final s = LearnStore(clock: () => now);
      await s.load(library: lib);
      return s;
    }

    test('limite quotidienne de nouvelles cartes', () async {
      final s = await make(smallLibrary(40));
      s.setNewPerDay(10);
      s.ensureDefaultDeck('A1');
      expect(s.activeDecks, ['essenziali_A1']);
      var q = s.queue();
      expect(q.where((e) => e.isNew).length, 10);
      for (final e in q.take(4)) {
        s.grade(e.id, Rating.good);
      }
      expect(s.newRemainingToday, 6);
      expect(s.counts(), (4, 6));
      // le lendemain : de nouveau 10 nouvelles, plus les 4 cartes à revoir
      now = t0.add(const Duration(days: 1));
      expect(s.newRemainingToday, 10);
      q = s.queue();
      expect(q.where((e) => e.isNew).length, 10);
      expect(q.where((e) => !e.isNew).length, 4);
    });

    test('persistance, série, prévision, maîtrise', () async {
      final s = await make(smallLibrary(5));
      s.grade('w0', Rating.easy); // 4 jours
      s.grade('w1', Rating.good); // apprentissage, 10 min
      now = t0.add(const Duration(days: 1));
      s.grade('w1', Rating.easy);
      expect(s.streak, 2);
      final f = s.forecast(7);
      expect(f.length, 7);
      expect(f.reduce((a, b) => a + b), 2);
      expect(f[3], 1); // w0 : 4 jours après t0 = 3 jours après « now »
      final again = await make(smallLibrary(5));
      expect(again.stateOf('w0').interval, 4);
      expect(again.reviewsToday, 1);
      expect(again.streak, 2);
      expect(again.learnedCount, 2);
      expect(again.masteredCount, 0);
      again.states['w2'] = CardState(
        phase: CardPhase.review,
        interval: 30,
        due: now.add(const Duration(days: 30)),
      );
      expect(again.masteredCount, 1);
      final p = again.progress(again.deck('essenziali_A1')!);
      expect((p.total, p.seen, p.mastered), (5, 3, 1));
    });

    test('import des mots sauvés en lisant', () async {
      final s = await make(smallLibrary(3));
      final words = [
        SavedWord(word: 'parola1', translation: 'mot', added: t0),
        SavedWord(
          word: 'Cammino',
          translation: 'chemin',
          context: 'Nel mezzo del cammin di nostra vita',
          docKey: 'inferno',
          box: 3,
          due: t0.add(const Duration(days: 2)),
          added: t0.add(const Duration(minutes: 1)),
        ),
      ];
      expect(s.importSavedWords(words), 2);
      expect(s.importSavedWords(words), 0); // idempotent
      final mine = s.mineDeck!;
      expect(mine.cardIds, ['w1', 'mine:cammino']); // carte du deck réutilisée
      expect(s.decks.first.id, LearnStore.mineDeckId);
      final c = s.card('mine:cammino')!;
      expect(c.fr, 'chemin');
      expect(c.ex, contains('cammin'));
      // boîte de Leitner 3 → intervalle 7 jours, échéance conservée
      expect(s.stateOf('mine:cammino').phase, CardPhase.review);
      expect(s.stateOf('mine:cammino').interval, 7);
      expect(s.stateOf('w1').isNew, isTrue);
      // les nouvelles des mots sauvés entrent dans la file globale
      expect(s.queue().map((e) => e.id), contains('w1'));
      final reloaded = await make(smallLibrary(3));
      expect(reloaded.mineDeck!.cardIds, ['w1', 'mine:cammino']);
      expect(reloaded.card('mine:cammino')!.fr, 'chemin');
    });

    test('distracteurs du QCM : 3 traductions différentes', () async {
      final s = await make(diskLibrary());
      final d = s.library.deck('essenziali_A1')!;
      final c = s.card(d.cardIds[10])!;
      final ds = s.distractors(c, deck: d);
      expect(ds.length, 3);
      expect(ds.map((e) => e.fr).toSet().length, 3);
      expect(ds.map((e) => e.fr), isNot(contains(c.fr)));
    });

    test('exercices : QCM pour une nouvelle, variés ensuite', () {
      const c = VocabCard(
        id: 'a',
        it: 'gatto',
        fr: 'chat',
        ex: 'Il gatto dorme.',
      );
      expect(pickExercise(c, CardState()), Exercise.choice);
      final mature = CardState(phase: CardPhase.review, interval: 30, reps: 5);
      final kinds = {
        for (var i = 0; i < 10; i++) pickExercise(c, mature, salt: i),
      };
      expect(
        kinds,
        containsAll([Exercise.produce, Exercise.cloze, Exercise.listen]),
      );
      final young = CardState(phase: CardPhase.learning, reps: 1);
      final yk = {for (var i = 0; i < 10; i++) pickExercise(c, young, salt: i)};
      expect(yk, isNot(contains(Exercise.choice)));
      expect(yk, contains(Exercise.recall));
    });
  });

  test(
    'étoile retirée : le mot quitte les révisions, sans rien perdre',
    () async {
      SharedPreferences.setMockInitialValues({});
      final app = AppStore();
      await app.load();
      final s = LearnStore(clock: () => t0);
      await s.load(library: smallLibrary(6));
      app.toggleWord('zibaldone', 'recueil');
      app.toggleWord('gatto', 'chat');
      expect(s.syncFromAppStore(app), 2);
      s.grade('mine:zibaldone', Rating.easy);
      final reps = s.stateOf('mine:zibaldone').reps;
      expect(s.forecast(60).reduce((a, b) => a + b), 1);

      app.toggleWord('zibaldone', 'recueil');
      s.syncFromAppStore(app);
      expect(s.mineDeck!.cardIds, ['mine:gatto']);
      expect(s.queue().map((e) => e.id), isNot(contains('mine:zibaldone')));
      expect(s.forecast(60).reduce((a, b) => a + b), 0);

      // toujours retiré après redémarrage
      final again = LearnStore(clock: () => t0);
      await again.load(library: smallLibrary(6));
      expect(again.forecast(60).reduce((a, b) => a + b), 0);

      // rajouté : la progression est intacte
      app.toggleWord('zibaldone', 'recueil');
      s.syncFromAppStore(app);
      expect(s.stateOf('mine:zibaldone').reps, reps);
      expect(s.forecast(60).reduce((a, b) => a + b), 1);
    },
  );

  group('écrans', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('accueil Impara puis session complète', (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final learn = LearnStore(clock: () => t0);
      await tester.runAsync(() => learn.load(library: smallLibrary(6)));
      learn.setNewPerDay(2);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: learn),
            Provider.value(value: Access(true, const [])),
          ],
          child: const MaterialApp(home: LearnScreen()),
        ),
      );
      await tester.pump();
      expect(find.text('Ripasso del giorno'), findsOneWidget);
      expect(find.text('Essenziali A1'), findsOneWidget);
      expect(learn.activeDecks, ['essenziali_A1']);

      await tester.tap(find.textContaining('Commencer'));
      await tester.pumpAndSettle();
      // deux nouvelles cartes : QCM
      expect(find.text('Nouveau mot · choisissez le sens'), findsOneWidget);
      var guard = 0;
      while (find.text('Sessione finita').evaluate().isEmpty && guard++ < 30) {
        if (find
            .text('Nouveau mot · choisissez le sens')
            .evaluate()
            .isNotEmpty) {
          await tester.tap(find.byType(OutlinedButton).first);
        } else if (find.text('Voir la réponse').evaluate().isNotEmpty) {
          await tester.tap(find.text('Voir la réponse'));
        } else if (find.text('Vérifier').evaluate().isNotEmpty) {
          await tester.enterText(find.byType(TextField), 'parola');
          await tester.tap(find.text('Vérifier'));
        }
        await tester.pump();
        // les 4 notes affichent l'intervalle prévu
        expect(find.text('Facile'), findsOneWidget);
        await tester.tap(find.text('Facile'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Sessione finita'), findsOneWidget);
      expect(learn.newToday, 2);
      expect(learn.stateOf('w0').phase, CardPhase.review);
    });

    testWidgets(
      'tous les exercices se rendent (rappel, production, écoute, trous)',
      (tester) async {
        tester.view.physicalSize = const Size(1170, 2532);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final learn = LearnStore(clock: () => t0);
        await tester.runAsync(() => learn.load(library: smallLibrary(12)));
        for (var i = 0; i < 12; i++) {
          learn.states['w$i'] = CardState(
            phase: CardPhase.review,
            interval: i.isEven ? 2 : 20,
            due: t0,
            reps: i,
          );
        }
        final deck = learn.deck('essenziali_A1')!;
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: learn,
            child: MaterialApp(home: FlashcardSessionScreen(deck: deck)),
          ),
        );
        await tester.pump();
        final seen = <String>{};
        var guard = 0;
        while (find.text('Sessione finita').evaluate().isEmpty &&
            guard++ < 40) {
          for (final h in [
            'Italien → français',
            'Français → italien',
            'Écoute',
            'Phrase à trous',
          ]) {
            if (find.text(h).evaluate().isNotEmpty) seen.add(h);
          }
          if (find.text('Voir la réponse').evaluate().isNotEmpty) {
            await tester.tap(find.text('Voir la réponse'));
          } else {
            await tester.enterText(find.byType(TextField), 'parola');
            await tester.tap(find.text('Vérifier'));
          }
          await tester.pump();
          await tester.tap(find.text('Bien'));
          await tester.pumpAndSettle();
        }
        expect(find.text('Sessione finita'), findsOneWidget);
        expect(seen.length, greaterThanOrEqualTo(3), reason: '$seen');
        expect(learn.reviewsToday, 12);
      },
    );
  });
}
