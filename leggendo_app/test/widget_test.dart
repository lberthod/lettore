import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:leggendo/audio/reader_audio.dart';
import 'package:leggendo/models.dart';
import 'package:leggendo/store.dart';

ReadingDoc load(String id) => ReadingDoc.fromJson(
  jsonDecode(File('assets/content/texts/$id.json').readAsStringSync()),
  key: id,
  audioPath: id,
  level: 'A1',
);

void main() {
  test('découpage en phrases identique au web, index plats', () {
    final doc = load('a_scuola');
    final s = doc.sentences;
    expect(s.length, 11);
    expect(s.first.display, "— Scusi, professore, non ho capito l'esercizio.");
    expect([for (final x in s) x.index], List.generate(11, (i) => i));
    // toutes les phrases ont une traduction
    for (final x in s) {
      expect(doc.translateSentence(x.display), isNotNull, reason: x.display);
    }
  });

  test('traduction de mots avec élision', () {
    final doc = load('a_scuola');
    expect(doc.translateWord('Grazie'), 'merci');
    expect(doc.translateWord("l'esercizio"), isNotNull);
  });

  test('tous les textes se chargent', () {
    final dir = Directory('assets/content/texts');
    var n = 0;
    for (final f in dir.listSync().whereType<File>()) {
      final name = f.uri.pathSegments.last;
      if (name == 'index.json' || name == 'category.json') continue;
      final doc = load(name.replaceAll('.json', ''));
      expect(doc.sentences, isNotEmpty, reason: name);
      n++;
    }
    expect(n, greaterThan(400));
  });

  test('tous les chapitres des livres se chargent', () {
    var n = 0;
    for (final f in Directory(
      'assets/content/books',
    ).listSync(recursive: true).whereType<File>()) {
      final name = f.uri.pathSegments.last;
      if (!name.endsWith('.json') ||
          name == 'index.json' ||
          name == 'book.json') {
        continue;
      }
      final doc = ReadingDoc.fromJson(
        jsonDecode(f.readAsStringSync()),
        key: name,
        audioPath: name,
        level: 'B1',
      );
      expect(doc.sentences, isNotEmpty, reason: name);
      for (final q in doc.questions) {
        expect(q.q, isNotEmpty, reason: name);
        expect(q.correct, inInclusiveRange(0, q.options.length - 1));
      }
      n++;
    }
    expect(n, 103);
  });

  test('répétition espacée : boîte qui monte, retombe à zéro', () {
    final w = SavedWord(word: 'casa', translation: 'maison');
    w.grade(true);
    expect(w.box, 1);
    expect(w.isDue, isFalse);
    w.grade(false);
    expect(w.box, 0);
  });

  test('temps mot à mot recalés sur les mots de l\'app', () {
    const t = [
      WordTiming('Scusi,', 0.18, 0.58),
      WordTiming('professore,', 0.78, 1.43),
      WordTiming('non', 1.75, 1.89),
      // « ho » manquant chez l'aligneur
      WordTiming('capito', 2.05, 2.37),
      WordTiming("l'esercizio.", 2.46, 3.1),
    ];
    final r = alignTimingsToWords(
      "— Scusi, professore, non ho capito l'esercizio.",
      t,
    );
    expect(r, [0.18, 0.78, 1.75, null, 2.05, 2.46]);
    // nombre en chiffres : ignoré par l'app, sans décaler la suite
    final r2 = alignTimingsToWords('Nel 1861, Roma', const [
      WordTiming('Nel', 0.0, 0.2),
      WordTiming('1861,', 0.3, 1.5),
      WordTiming('Roma', 1.6, 2.0),
    ]);
    expect(r2, [0.0, 1.6]);
  });
}
