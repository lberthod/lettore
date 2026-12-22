import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../content_repo.dart';
import '../models.dart';
import '../premium/premium.dart';
import '../store.dart';
import '../ui/art.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// Ce que contient vraiment l'édition proposée, quand elle n'est pas intégrale.
const _excerpts = {
  'inferno': 'Extraits : 6 chants sur 34',
  'il-principe': 'Extraits : 5 chapitres sur 26',
  'novelle-della-nonna': 'Sélection de 5 nouvelles',
};

class BookScreen extends StatelessWidget {
  final Book book;
  const BookScreen({super.key, required this.book});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppStore>();
    final t = Theme.of(context);
    final keys = [
      for (final c in book.chapters) ContentRepo.chapterKey(book.id, c.id),
    ];
    final done = keys.where((k) => s.progressOf(k)?.finished == true).length;
    final nextIdx = keys.indexWhere((k) => s.progressOf(k)?.finished != true);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: Padding(
          padding: const EdgeInsets.all(6),
          child: IconButton.filledTonal(
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            icon: const BackButtonIcon(),
            onPressed: () => Navigator.maybePop(context),
          ),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          SceneHeader(
            path: ArtPath.book(book.id),
            height: 230,
            child: const SizedBox.shrink(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BookCover(book, width: 110, onTap: () {}),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.title,
                        style: TextStyle(
                          fontFamily: readingFont,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(book.author, style: t.textTheme.titleSmall),
                      const SizedBox(height: 10),
                      if (_excerpts[book.id] case final note?)
                        Text(
                          note,
                          style: t.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      if (book.levelNote != null)
                        Text(book.levelNote!, style: t.textTheme.bodySmall),
                      const SizedBox(height: 10),
                      Text(
                        '$done / ${book.chapters.length} chapitres lus',
                        style: t.textTheme.labelMedium,
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: book.chapters.isEmpty
                            ? 0
                            : done / book.chapters.length,
                      ),
                      const SizedBox(height: 14),
                      if (nextIdx >= 0)
                        FilledButton.icon(
                          icon: const Icon(Icons.menu_book),
                          label: Text(done == 0 ? 'Commencer' : 'Continuer'),
                          onPressed: () => openChapter(
                            context,
                            book,
                            book.chapters[nextIdx],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 32),
          for (var i = 0; i < book.chapters.length; i++)
            ListTile(
              leading: CircleAvatar(
                radius: 16,
                backgroundColor: s.progressOf(keys[i])?.finished == true
                    ? t.colorScheme.secondary
                    : t.colorScheme.surfaceContainerHighest,
                child: s.progressOf(keys[i])?.finished == true
                    ? const Icon(Icons.check, size: 16, color: Colors.white)
                    : Text('${i + 1}', style: const TextStyle(fontSize: 13)),
              ),
              title: Text(
                book.chapters[i].title.isEmpty
                    ? 'Capitolo ${i + 1}'
                    : book.chapters[i].title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: context.watch<Access>().canReadChapter(i)
                  ? null
                  : const Icon(Icons.lock_outline, size: 18),
              onTap: () => openChapter(context, book, book.chapters[i]),
            ),
        ],
      ),
    );
  }
}
