import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:leggendo/models.dart';
import 'package:leggendo/premium/premium.dart';
import 'package:leggendo/store.dart';

void main() {
  final texts = [
    for (final t in jsonDecode(
      File('assets/content/texts/index.json').readAsStringSync(),
    ) as List)
      TextMeta.fromJson(t),
  ];

  test('gratuit : tous les A1 et 10 assaggi par niveau supérieur', () {
    final a = Access(false, texts);
    final readable = texts.where((t) => a.canReadText(t.id)).toList();
    final a1 = texts.where((t) => t.level == 'A1').length;
    expect(readable.length, a1 + 10 * 5);
    for (final l in ['A2', 'B1', 'B2', 'C1', 'C2']) {
      expect(readable.where((t) => t.level == l).length, 10, reason: l);
    }
  });

  test('Premium : tout est lisible', () {
    final a = Access(true, texts);
    expect(texts.every((t) => a.canReadText(t.id)), isTrue);
    expect(a.canReadChapter(12), isTrue);
    expect(a.canUseDeck('essenziali_C2'), isTrue);
  });

  test('gratuit : 2 chapitres par livre, mots limités', () {
    final a = Access(false, texts);
    expect(a.canReadChapter(0), isTrue);
    expect(a.canReadChapter(1), isTrue);
    expect(a.canReadChapter(2), isFalse);
    expect(a.studioVoiceFor('book:pinocchio/02'), isTrue);
    expect(a.studioVoiceFor('book:pinocchio/03'), isFalse);
    expect(a.canPlaySong(8), isTrue);
    expect(a.canPlaySong(9), isFalse);
    expect(a.canUseDeck('tema_viaggi'), isTrue);
    expect(a.canUseDeck('essenziali_A1'), isTrue);
    expect(a.canUseDeck('mine'), isTrue);
    expect(a.canUseDeck('essenziali_B1'), isFalse);
    final s = AppStore();
    for (var i = 0; i < Access.freeSavedWords; i++) {
      s.words['w$i'] = SavedWord(word: 'w$i', translation: 't');
    }
    expect(a.canSaveMoreWords(s), isFalse);
    expect(Access(true, texts).canSaveMoreWords(s), isTrue);
  });
}
