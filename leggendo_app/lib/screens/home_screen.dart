import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../canzoni/canzoni.dart';
import '../content_repo.dart';
import '../models.dart';
import '../premium/premium.dart';
import 'canzoni_screen.dart';
import 'paywall_screen.dart';
import '../store.dart';
import '../ui/art.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import '../learn/learn_store.dart';
import 'flashcard_session_screen.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback onOpenLibrary;
  const HomeScreen({super.key, required this.onOpenLibrary});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Buongiorno';
    if (h < 18) return 'Buon pomeriggio';
    return 'Buonasera';
  }

  /// Sélection du jour : textes du niveau non terminés, ordre stable sur la journée.
  List<TextMeta> _picks(ContentRepo repo, AppStore s, Access access) {
    final day = DateTime.now().difference(DateTime(2026)).inDays;
    final pool =
        repo.texts
            .where(
              (t) => t.level == s.level && s.progressOf(t.id)?.finished != true,
            )
            .toList()
          ..sort(
            (a, b) => ((a.id.hashCode ^ day) & 0xffff).compareTo(
              (b.id.hashCode ^ day) & 0xffff,
            ),
          );
    if (access.premium) return pool.take(4).toList();
    // gratuit : des textes lisibles (A1 + assaggi offerts), puis un aperçu verrouillé
    var free = pool.where((t) => access.canReadText(t.id)).toList();
    if (free.length < 3) {
      free = [
        ...free,
        ...repo.texts.where(
          (t) =>
              access.canReadText(t.id) &&
              t.level != s.level &&
              s.progressOf(t.id)?.finished != true,
        ),
      ];
    }
    final teaser = pool.where((t) => !access.canReadText(t.id)).take(1);
    return [...free.take(3), ...teaser];
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppStore>();
    final repo = context.read<ContentRepo>();
    final t = Theme.of(context);
    final cont = s.inProgress.take(3).toList();
    final due = context.watch<LearnStore>().counts().$1;
    final access = context.watch<Access>();
    final picks = _picks(repo, s, access);
    final books = repo.books.where((b) => b.level == s.level).toList()
      ..addAll(repo.books.where((b) => b.level != s.level));

    final songs = context.watch<CanzoniRepo>().songs;

    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              SceneHeader(
                path: ArtPath.sceneOfHour(DateTime.now().hour),
                height: 270,
                scroll: _scroll,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _greeting(),
                              style: TextStyle(
                                fontFamily: readingFont,
                                fontSize: 34,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Niveau ${s.level} · ${s.finishedCount} texte${s.finishedCount > 1 ? 's' : ''} lu${s.finishedCount > 1 ? 's' : ''}',
                              style: t.textTheme.bodyMedium?.copyWith(
                                color: t.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _StreakBadge(streak: s.streak),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: _GoalCard(
                  minutes: s.todayMinutes,
                  goal: s.dailyGoalMinutes,
                ),
              ),
              if (!access.premium)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: _PremiumBanner(),
                ),
              if (due > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Card(
                    color: t.colorScheme.secondary.withValues(alpha: 0.1),
                    child: ListTile(
                      leading: Icon(
                        Icons.style,
                        color: t.colorScheme.secondary,
                      ),
                      title: Text(
                        'Ripasso: $due carte${due > 1 ? 's' : ''} à revoir',
                      ),
                      subtitle: const Text('Quelques secondes chacun'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              const FlashcardSessionScreen(deck: null),
                        ),
                      ),
                    ),
                  ),
                ),
              if (cont.isNotEmpty) ...[
                const SectionTitle('Riprendi'),
                for (final e in cont)
                  if (describeKey(repo, e.key) case final d?)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.fromLTRB(
                            10,
                            4,
                            14,
                            4,
                          ),
                          leading: ProgressRing(
                            value: e.value.ratio,
                            size: 54,
                            stroke: 3.5,
                            child: Art(
                              artOfKey(repo, e.key),
                              width: 42,
                              height: 42,
                              radius: 21,
                            ),
                          ),
                          title: Text(
                            d.$1,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: readingFont,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            d.$2 ?? '${(e.value.ratio * 100).round()} % lu',
                          ),
                          trailing: const Icon(Icons.play_arrow_rounded),
                          onTap: () => openKey(context, e.key),
                        ),
                      ),
                    ),
              ],
              SectionTitle(
                'Per te oggi',
                action: 'Tout voir',
                onAction: widget.onOpenLibrary,
              ),
              for (final m in picks)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: TextTile(m),
                ),
              const SectionTitle('Classici'),
              SizedBox(
                height: 250,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: books.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 14),
                  itemBuilder: (_, i) => BookCover(books[i]),
                ),
              ),
              if (songs.isNotEmpty) ...[
                SectionTitle(
                  'Apprendre en chantant',
                  action: 'Tout voir',
                  onAction: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const CanzoniScreen()),
                  ),
                ),
                SizedBox(
                  height: 200,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: songs.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 14),
                    itemBuilder: (_, i) =>
                        SizedBox(width: 144, child: SongCard(songs[i])),
                  ),
                ),
              ],
            ],
          ),
        ),
        // au défilement, la barre d'état reste lisible
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: top,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _scroll,
              builder: (_, _) => ColoredBox(
                color: t.colorScheme.surface.withValues(
                  alpha: _scroll.hasClients
                      ? ((_scroll.offset - 120) / 100).clamp(0.0, 0.95)
                      : 0,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _StreakBadge extends StatelessWidget {
  final int streak;
  const _StreakBadge({required this.streak});

  @override
  Widget build(BuildContext context) {
    final on = streak > 0;
    return Tooltip(
      message: 'Jours de lecture consécutifs',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.local_fire_department,
              size: 20,
              color: on ? Palette.terracotta : Colors.grey,
            ),
            const SizedBox(width: 4),
            Text(
              '$streak',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: on ? Palette.terracotta : Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  final int minutes;
  final int goal;
  const _GoalCard({required this.minutes, required this.goal});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final ratio = (minutes / goal).clamp(0.0, 1.0);
    final done = minutes >= goal;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            ProgressRing(
              value: ratio,
              color: done ? t.colorScheme.secondary : t.colorScheme.primary,
              child: done
                  ? Icon(Icons.check, color: t.colorScheme.secondary)
                  : Text(
                      '$minutes',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    done ? 'Obiettivo raggiunto!' : 'Objectif du jour',
                    style: t.textTheme.titleMedium,
                  ),
                  Text(
                    done
                        ? '$minutes min de lecture aujourd\'hui. Bravo !'
                        : '$minutes / $goal min de lecture',
                    style: t.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PremiumBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final price = context.select<PremiumService, String>((p) => p.price);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => showPaywall(context),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            colors: [Palette.terracotta, Color(0xFFD9824E)],
          ),
        ),
        child: Row(
          children: [
            const Icon(Icons.workspace_premium, color: Colors.white, size: 30),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tutto Leggendo',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '466 textes, classiques, chansons, flashcards, dictionnaire · $price une fois',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.white),
          ],
        ),
      ),
    );
  }
}
