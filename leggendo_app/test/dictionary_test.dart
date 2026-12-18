import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leggendo/dictionary/dictionary_repo.dart';
import 'package:leggendo/dictionary/entry_card.dart';
import 'package:leggendo/screens/conjugation_screen.dart';
import 'package:leggendo/screens/dictionary_screen.dart';
import 'package:leggendo/store.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

DictionaryRepo diskRepo() =>
    DictionaryRepo(loader: (path) => File(path).readAsString());

void main() {
  final repo = diskRepo();

  test('clé de shard identique au site', () {
    expect(DictionaryRepo.shardKey('Andare'), 'a');
    expect(DictionaryRepo.shardKey('è'), '_');
    expect(DictionaryRepo.shardKey('  zio'), 'z');
    expect(DictionaryRepo.shardKey("'ndrangheta"), '_');
  });

  test('forme fléchie → lemme → fiche', () async {
    final e = await repo.lookup('belle');
    expect(e?.lemma, 'bello');
    final acqua = await repo.lookup('Acqua,');
    expect(acqua?.lemma, 'acqua');
    expect(acqua?.fr, 'eau');
    expect(acqua?.examples, isNotEmpty);
    expect(acqua?.definitionIt, isNotNull);
  });

  test('verbe conjugué', () async {
    final e = await repo.lookup('andavo');
    expect(e?.lemma, 'andare');
    expect(e?.isVerb, isTrue);
    expect(e?.pos, contains('verbo'));
    expect((await repo.lookup('È'))?.lemma, 'essere');
    expect((await repo.lookup('sono'))?.lemma, 'essere');
  });

  test('élision et apostrophes typographiques', () async {
    expect((await repo.lookup("l'esercizio"))?.lemma, 'esercizio');
    expect((await repo.lookup('L’esercizio'))?.lemma, 'esercizio');
    expect((await repo.lookup('dell’acqua'))?.lemma, 'acqua');
    expect((await repo.lookup('«l\'acqua»'))?.lemma, 'acqua');
  });

  test('mot absent', () async {
    expect(await repo.lookup('xyzzyqua'), isNull);
    expect(await repo.lookup('   '), isNull);
    expect(await repo.conjugation('casa'), isNull);
  });

  test('nom propre en repli', () async {
    final p = await repo.properNoun('Adamo');
    expect(p?.fr, 'Adam');
  });

  test('conjugaison de « essere »', () async {
    final c = (await repo.conjugation('essere'))!;
    expect(c.tenses['presente']?['io'], 'sono');
    expect(c.tenses['presente']?['lui/lei'], 'è');
    expect(c.tenses['imperfetto']?['noi'], 'eravamo');
    expect(c.tenses['futuro']?['loro'], 'saranno');
    expect(c.auxiliary, 'essere');
    expect(c.pastParticiple, 'stato/a');
    expect(c.gerund, 'essendo');
    expect(c.moods.map((m) => m.label), [
      'Indicativo',
      'Congiuntivo',
      'Condizionale',
      'Imperativo',
    ]);
    // forme conjuguée acceptée
    expect((await repo.conjugation('siete'))?.verb, 'essere');
  });

  test('conjugaison de « andare »', () async {
    final c = (await repo.conjugation('andare'))!;
    expect(c.tenses['presente']?['io'], 'vado');
    expect(c.tenses['futuro']?['io'], 'andrò');
    expect(c.tenses['congiuntivoPresente']?['loro'], 'vadano');
    // « lei » des données normalisé en « lui/lei »
    expect(c.tenses['imperativo']?['lui/lei'], 'vada');
    expect(c.auxiliary, 'essere');
    expect(c.pastParticiple, 'andato');
    expect(c.gerund, 'andando');
    final imp = c.moods.last.tenses.single;
    expect(imp.rows.first, ('tu', "va'"));
    expect(imp.rows.length, 5);
  });

  test('gérondif déduit : irréguliers et pronominaux', () async {
    expect((await repo.conjugation('fare'))?.gerund, 'facendo');
    expect((await repo.conjugation('dire'))?.gerund, 'dicendo');
    expect((await repo.conjugation('avere'))?.auxiliary, 'avere');
    final r = (await repo.conjugation('coricarsi'))!;
    expect(r.auxiliary, 'essere');
    expect(r.gerund, 'coricandosi');
    expect((await repo.conjugation('andarsene'))?.gerund, 'andandosene');
    expect((await repo.conjugation('esserci'))?.gerund, 'essendoci');
    expect((await repo.conjugation('farcela'))?.auxiliary, 'avere');
  });

  test('recherche par préfixe, formes, accents, français', () async {
    final a = await repo.search('andar');
    expect(a.first.lemma, 'andare');
    final f = await repo.search('andavo');
    expect(f.first.lemma, 'andare');
    expect(f.first.viaForm, 'andavo');
    expect((await repo.search('citta')).map((h) => h.lemma), contains('città'));
    final fr = await repo.search('maison');
    expect(fr.map((h) => h.lemma), contains('casa'));
    expect(await repo.search(''), isEmpty);
    expect((await repo.search('a')).length, lessThanOrEqualTo(60));
  });

  test('toutes les tables de conjugaison se lisent', () {
    final dir = Directory('assets/content/dictionary/conjugations');
    var n = 0, noAux = 0, noGerund = 0;
    for (final f in dir.listSync().whereType<File>()) {
      final shard = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      for (final MapEntry(:key, :value) in shard.entries) {
        final c = Conjugation.fromJson(key, value as Map<String, dynamic>);
        expect(c.moods.first.tenses.first.rows.length, 6, reason: key);
        if (c.auxiliary == null) noAux++;
        if (c.gerund == null) noGerund++;
        n++;
      }
    }
    expect(n, 2507);
    expect(noAux, 0);
    expect(noGerund, 0);
  });

  group('widgets', () {
    late AppStore store;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      store = AppStore();
      await store.load();
    });

    Widget wrap(Widget child) => ChangeNotifierProvider.value(
      value: store,
      child: MaterialApp(home: child),
    );

    testWidgets('fiche d\'une forme fléchie + ⭐', (tester) async {
      final r = diskRepo();
      await tester.runAsync(() => r.lookup('andavo'));
      await tester.pumpWidget(
        wrap(DictionaryWordScreen(form: 'andavo', repo: r)),
      );
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(find.text('andare'), findsOneWidget);
      expect(find.text('Coniugazione'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.star_border));
      await tester.pump();
      expect(store.isSaved('andare'), isTrue);
    });

    testWidgets('tableau de conjugaison', (tester) async {
      final r = diskRepo();
      await tester.runAsync(() async {
        await r.conjugation('essere');
        await r.entry('essere');
      });
      await tester.pumpWidget(wrap(ConjugationScreen(verb: 'essere', repo: r)));
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Indicativo'), findsOneWidget);
      expect(find.text('sono'), findsWidgets);
      expect(find.text('essendo'), findsOneWidget);
    });

    testWidgets('carte : mot absent', (tester) async {
      final r = diskRepo();
      await tester.runAsync(() async {
        await r.lookup('xyzzyqua');
        await r.properNoun('xyzzyqua');
      });
      await tester.pumpWidget(
        wrap(
          Scaffold(
            body: DictionaryEntryCard(form: 'xyzzyqua', repo: r),
          ),
        ),
      );
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('pas dans le dictionnaire'), findsOneWidget);
    });
  });
}
