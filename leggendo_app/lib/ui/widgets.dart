import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../content_repo.dart';
import '../models.dart';
import '../premium/premium.dart';
import '../screens/paywall_screen.dart';
import '../screens/book_screen.dart';
import '../screens/reader_screen.dart';
import '../store.dart';
import 'art.dart';
import 'theme.dart';

void openText(BuildContext context, String id) {
  if (!context.read<Access>().canReadText(id)) {
    showPaywall(context, PaywallReason.text);
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ReaderScreen(loader: (repo) => repo.text(id)),
    ),
  );
}

void openBook(BuildContext context, Book b) {
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => BookScreen(book: b)));
}

void openChapter(BuildContext context, Book b, BookChapter c) {
  if (!context.read<Access>().canReadChapter(b.chapters.indexOf(c))) {
    showPaywall(context, PaywallReason.chapter);
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ReaderScreen(
        loader: (repo) => repo.chapter(b, c),
        nextChapter: () {
          final i = b.chapters.indexOf(c);
          return i + 1 < b.chapters.length ? (b, b.chapters[i + 1]) : null;
        },
      ),
    ),
  );
}

/// Ouvre un document à partir de sa clé de progression.
void openKey(BuildContext context, String key) {
  final repo = context.read<ContentRepo>();
  if (key.startsWith('book:')) {
    final parts = key.substring(5).split('/');
    final b = repo.book(parts[0]);
    if (b == null) return;
    final c = b.chapters.firstWhere(
      (c) => c.id == parts[1],
      orElse: () => b.chapters.first,
    );
    openChapter(context, b, c);
  } else {
    openText(context, key);
  }
}

/// Titre lisible d'une clé de progression.
(String title, String? subtitle, String level)? describeKey(
  ContentRepo repo,
  String key,
) {
  if (key.startsWith('book:')) {
    final parts = key.substring(5).split('/');
    final b = repo.book(parts[0]);
    if (b == null) return null;
    final i = b.chapters.indexWhere((c) => c.id == parts[1]);
    return (b.title, 'Chapitre ${i + 1} sur ${b.chapters.length}', b.level);
  }
  final m = repo.meta(key);
  if (m == null) return null;
  return (m.title, null, m.level);
}

/// Illustration d'une clé de progression : couverture du livre ou thème du texte.
String artOfKey(ContentRepo repo, String key) => key.startsWith('book:')
    ? ArtPath.book(key.substring(5).split('/').first)
    : ArtPath.theme(repo.meta(key)?.theme ?? '');

class TextTile extends StatelessWidget {
  final TextMeta meta;
  const TextTile(this.meta, {super.key});

  @override
  Widget build(BuildContext context) {
    final repo = context.read<ContentRepo>();
    final p = context.select<AppStore, DocProgress?>(
      (s) => s.progressOf(meta.id),
    );
    final genre = repo.taxonomy.genre(meta.genre);
    final theme = repo.taxonomy.theme(meta.theme);
    final t = Theme.of(context);
    final access = context.watch<Access>();
    final locked = !access.canReadText(meta.id);
    final sample = access.isSample(meta.id) && meta.level != 'A1';
    return Pressable(
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openText(context, meta.id),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (meta.theme != null) ...[
                  Art(
                    ArtPath.theme(meta.theme!),
                    width: 78,
                    height: 96,
                    radius: 12,
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          LevelBadge(meta.level, small: true),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              [
                                if (genre != null)
                                  '${genre.icon} ${genre.name}',
                                if (theme != null) theme.name,
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.textTheme.labelSmall?.copyWith(
                                color: t.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (locked)
                            Icon(
                              Icons.lock_outline,
                              size: 16,
                              color: t.colorScheme.onSurfaceVariant,
                            )
                          else if (sample)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: t.colorScheme.primary.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Offert',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: t.colorScheme.primary,
                                ),
                              ),
                            )
                          else if (p?.finished == true)
                            Icon(
                              Icons.check_circle,
                              size: 18,
                              color: t.colorScheme.secondary,
                            )
                          else
                            Text(
                              '${meta.minutes} min',
                              style: t.textTheme.labelSmall,
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        meta.title,
                        style: TextStyle(
                          fontFamily: readingFont,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (meta.excerpt.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          meta.excerpt,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: t.textTheme.bodySmall?.copyWith(
                            color: t.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (p != null && !p.finished && p.sentence > 0) ...[
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: p.ratio,
                            minHeight: 4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BookCover extends StatelessWidget {
  final Book book;
  final double width;
  final VoidCallback? onTap;
  const BookCover(this.book, {super.key, this.width = 130, this.onTap});

  static const _colors = [
    Color(0xFF8C3B2E),
    Color(0xFF3F5A3A),
    Color(0xFF2F4A6B),
    Color(0xFF6B4A2F),
    Color(0xFF5A3A5E),
    Color(0xFF2F5E5A),
  ];

  @override
  Widget build(BuildContext context) {
    final c = _colors[book.id.hashCode.abs() % _colors.length];
    return Pressable(
      onTap: onTap ?? () => openBook(context, book),
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 0.68,
              child: LayoutBuilder(
                builder: (context, box) {
                  // police proportionnelle à la largeur : pas de mot coupé en deux
                  final fs = (box.maxWidth / 8.5).clamp(10.0, 17.0);
                  return Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Art(
                          ArtPath.book(book.id),
                          width: box.maxWidth,
                          fallback: const SizedBox.expand(),
                        ),
                        // voile teinté : le titre reste lisible sur l'image
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                c.withValues(alpha: 0),
                                Color.lerp(
                                  c,
                                  Colors.black,
                                  0.35,
                                )!.withValues(alpha: 0.93),
                              ],
                              stops: const [0.4, 0.78],
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Flexible(
                                child: Text(
                                  book.title,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: readingFont,
                                    color: Colors.white,
                                    fontSize: fs,
                                    height: 1.15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                book.author,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  fontSize: fs * 0.7,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                LevelBadge(book.level, small: true),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '${book.chapters.length} ch.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  const SectionTitle(this.title, {super.key, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 12, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontFamily: readingFont,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}
