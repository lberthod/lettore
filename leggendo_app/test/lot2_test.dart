// Verrous du lot 2 : cartes et dictionnaire corrigés, « Primi passi »,
// contrastes lisibles.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leggendo/dictionary/dictionary_repo.dart';
import 'package:leggendo/learn/learn_store.dart';
import 'package:leggendo/learn/vocab.dart';
import 'package:leggendo/premium/premium.dart';
import 'package:leggendo/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final lib = DeckLibrary.fromJson(
    jsonDecode(File('assets/learn/decks.json').readAsStringSync())
        as Map<String, dynamic>,
  );
  final dict = DictionaryRepo(loader: (p) => File(p).readAsString());

  group('cartes', () {
    test('chaque exemple contient le mot de la carte', () {
      final bad = [
        for (final c in lib.cards.values)
          if (c.cloze == null) c.id,
      ];
      expect(bad, isEmpty);
    });

    test('chaque deck ne cite que des cartes existantes, sans doublon', () {
      for (final d in lib.decks) {
        expect(d.cardIds.where((id) => !lib.cards.containsKey(id)), isEmpty);
        expect(d.cardIds.toSet().length, d.cardIds.length, reason: d.id);
      }
    });

    test('posto, punto et attesa sont des noms', () {
      expect(lib.cards['posto']!.display, 'il posto');
      expect(lib.cards['punto']!.display, 'il punto');
      expect(lib.cards['attesa']!.display, "l'attesa");
      expect(lib.cards['porre']!.ex, isNot(contains(' posto ')));
    });

    test('Primi passi : premier, gratuit, avec les mots de base', () {
      final d = lib.decks.first;
      expect(d.id, LearnStore.firstDeckId);
      expect(d.cardIds.length, inInclusiveRange(80, 110));
      for (final w in ['ciao', 'sì', 'dove', 'quando', 'sorella', 'cinque']) {
        expect(d.cardIds, contains(w));
      }
      expect(const {'primi_passi'}.difference(Access.freeDeckIds), isEmpty);
      final a1 = lib.deck('essenziali_A1')!.cardIds.toSet();
      expect(a1.intersection(d.cardIds.toSet()), isEmpty);
    });
  });

  group('LearnStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('un débutant commence par Primi passi', () async {
      final s = LearnStore();
      await s.load(library: lib);
      s.ensureDefaultDeck('A1');
      expect(s.activeDecks, ['primi_passi', 'essenziali_A1']);
      final first = lib.deck('primi_passi')!.cardIds.toSet();
      expect(s.queue().every((q) => first.contains(q.id)), isTrue);
    });

    test('un niveau supérieur garde son deck', () async {
      final s = LearnStore();
      await s.load(library: lib);
      s.ensureDefaultDeck('B1');
      expect(s.activeDecks, ['essenziali_B1']);
    });

    test('les synonymes de même sens sont acceptés', () async {
      final s = LearnStore();
      await s.load(library: lib);
      expect(s.synonyms(lib.cards['comprare']!), contains('acquistare'));
      expect(s.synonyms(lib.cards['capire']!), contains('comprendere'));
      expect(s.synonyms(lib.cards['cane']!), isEmpty);
    });
  });

  group('dictionnaire', () {
    test('les noms courants mènent à leur fiche', () async {
      for (final (form, lemma) in [
        ('posto', 'posto'),
        ('posti', 'posto'),
        ('punto', 'punto'),
        ('attesa', 'attesa'),
        ('ricordi', 'ricordo'),
        ('giochi', 'gioco'),
        ('sinistra', 'sinistra'),
      ]) {
        expect((await dict.lookup(form))?.lemma, lemma, reason: form);
      }
    });

    test(
      'mettere, diventare, sapere sont à l\'infinitif en français',
      () async {
        expect((await dict.entry('mettere'))!.shortFr, 'mettre');
        expect((await dict.entry('diventare'))!.shortFr, 'devenir');
        expect((await dict.entry('sapere'))!.shortFr, 'savoir');
      },
    );

    test('conjugaisons corrigées', () async {
      Future<String?> f(String v, String t, String p) async =>
          (await dict.conjugation(v))!.tenses[t]?[p];
      expect(await f('foderare', 'futuro', 'io'), 'fodererò');
      expect(await f('apprestare', 'futuro', 'io'), 'appresterò');
      expect(await f('roteare', 'presente', 'noi'), 'roteiamo');
      expect(await f('allegare', 'imperativo', 'tu'), 'allega');
      expect(await f('saltare', 'passatoProssimo', 'io'), 'ho saltato');
      expect(await f('dormire', 'imperativo', 'tu'), 'dormi');
    });
  });

  for (final b in Brightness.values) {
    testWidgets('pastilles et textes lisibles (${b.name})', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(b),
          home: Builder(
            builder: (context) {
              final t = Theme.of(context);
              for (final c in [
                ...Palette.levelColors.values,
                Palette.olive,
                Palette.terracotta,
              ]) {
                final x = tinted(context, c);
                expect(contrastRatio(x.fg, x.bg), greaterThan(4.5));
              }
              for (final bg in [t.colorScheme.surface, t.cardTheme.color!]) {
                for (final fg in [
                  t.colorScheme.primary,
                  t.colorScheme.secondary,
                  t.colorScheme.error,
                  t.colorScheme.onSurfaceVariant,
                ]) {
                  expect(contrastRatio(fg, bg), greaterThan(4.5));
                }
              }
              return const SizedBox();
            },
          ),
        ),
      );
    });
  }

  test('bannière Premium : blanc lisible sur les deux bouts du dégradé', () {
    for (final c in const [Palette.terracottaText, Color(0xFFAD5A22)]) {
      expect(contrastRatio(Colors.white, c), greaterThan(4.5));
    }
  });
}
