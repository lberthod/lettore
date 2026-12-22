import 'dart:convert';

import 'package:flutter/services.dart';

import 'models.dart';

/// Accès au catalogue embarqué (assets/content, copié par tool/sync_content.sh).
class ContentRepo {
  static const _base = 'assets/content';

  late final List<TextMeta> texts;
  late final Taxonomy taxonomy;
  late final List<Book> books;
  final Map<String, ReadingDoc> _cache = {};

  Future<void> load() async {
    final idx = jsonDecode(
      await rootBundle.loadString('$_base/texts/index.json'),
    ) as List;
    texts = [for (final t in idx) TextMeta.fromJson(t)];
    taxonomy = Taxonomy.fromJson(
      jsonDecode(await rootBundle.loadString('$_base/texts/category.json')),
    );

    final bidx = jsonDecode(
      await rootBundle.loadString('$_base/books/index.json'),
    ) as List;
    Future<Book?> loadBook(Map b) async {
      final id = b['id'] as String;
      try {
        final meta = jsonDecode(
          await rootBundle.loadString('$_base/books/$id/book.json'),
        ) as Map<String, dynamic>;
        return Book(
          id: id,
          title: b['title'] as String,
          author: (b['author'] ?? '') as String,
          level: (b['level'] ?? 'B1') as String,
          levelNote: meta['levelNote'] as String?,
          wordCount: (b['wordCount'] ?? 0) as int,
          chapters: [
            for (final c in meta['chapters'] as List)
              BookChapter(c['id'] as String, (c['title'] ?? '') as String),
          ],
        );
      } catch (_) {
        return null; // livre incomplet dans les assets : ignoré
      }
    }

    final out = [
      for (final b in await Future.wait([for (final b in bidx) loadBook(b)]))
        ?b,
    ];
    books = out;
  }

  TextMeta? meta(String id) {
    for (final t in texts) {
      if (t.id == id) return t;
    }
    return null;
  }

  Book? book(String id) {
    for (final b in books) {
      if (b.id == id) return b;
    }
    return null;
  }

  Future<ReadingDoc> text(String id) async {
    final key = id;
    if (_cache[key] != null) return _cache[key]!;
    final j = jsonDecode(await rootBundle.loadString('$_base/texts/$id.json'));
    final m = meta(id);
    final doc = ReadingDoc.fromJson(
      j,
      key: key,
      audioPath: id,
      level: m?.level ?? j['level'] ?? 'A1',
    );
    return _cache[key] = doc;
  }

  Future<ReadingDoc> chapter(Book b, BookChapter c) async {
    final key = chapterKey(b.id, c.id);
    if (_cache[key] != null) return _cache[key]!;
    final file = '${b.id}-${c.id}';
    final j = jsonDecode(
      await rootBundle.loadString('$_base/books/${b.id}/$file.json'),
    );
    final doc = ReadingDoc.fromJson(
      j,
      key: key,
      audioPath: 'books/${b.id}/$file',
      level: b.level,
      subtitle: '${b.title} · ${b.author}',
    );
    return _cache[key] = doc;
  }

  /// Chapitre présent dans les assets ? (certains livres sont partiels)
  Future<bool> hasChapter(Book b, BookChapter c) async {
    try {
      await rootBundle.load('$_base/books/${b.id}/${b.id}-${c.id}.json');
      return true;
    } catch (_) {
      return false;
    }
  }

  static String chapterKey(String bookId, String chapterId) =>
      'book:$bookId/$chapterId';
}
