import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../canzoni/canzoni.dart';
import '../premium/premium.dart';
import '../ui/art.dart';
import '../ui/theme.dart';
import 'canzone_screen.dart';
import 'paywall_screen.dart';

/// Ouvre une chanson, ou la page Premium si elle n'est pas offerte.
void openSong(BuildContext context, Song s) {
  if (!context.read<Access>().canPlaySong(s.n)) {
    showPaywall(context, PaywallReason.song);
    return;
  }
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => CanzoneScreen(song: s)));
}

class CanzoniScreen extends StatelessWidget {
  const CanzoniScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<CanzoniRepo>();
    final t = Theme.of(context);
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
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          SceneHeader(
            path: ArtPath.scene('musica'),
            height: 280,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CantaLingua',
                    style: TextStyle(
                      fontFamily: readingFont,
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Écoutez, chantez en karaoké, puis complétez les paroles.',
                    style: t.textTheme.bodyMedium?.copyWith(
                      color: t.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (repo.songs.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('Aucune chanson pour l’instant.')),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 210,
                mainAxisSpacing: 18,
                crossAxisSpacing: 16,
                childAspectRatio: 0.74,
              ),
              itemCount: repo.songs.length,
              itemBuilder: (_, i) => SongCard(repo.songs[i]),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pochette d'une chanson, avec son titre et la progression.
class SongCard extends StatelessWidget {
  final Song song;
  const SongCard(this.song, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final p = context.watch<CanzoniRepo>().progressOf(song.id);
    final open = context.watch<Access>().canPlaySong(song.n);
    return Pressable(
      onTap: () => openSong(context, song),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (_, box) => Stack(
                fit: StackFit.expand,
                children: [
                  Hero(
                    tag: 'song-${song.id}',
                    child: Art(
                      ArtPath.song(song.id),
                      width: box.maxWidth,
                      height: box.maxHeight,
                      radius: 16,
                    ),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: open
                            ? Palette.terracotta
                            : Colors.black.withValues(alpha: 0.55),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        open ? Icons.play_arrow_rounded : Icons.lock_outline,
                        color: Colors.white,
                        size: open ? 24 : 18,
                      ),
                    ),
                  ),
                  if (p.best != null || p.listened)
                    Positioned(
                      left: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          p.best != null ? '★ ${p.best} %' : '♪ écoutée',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            song.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: readingFont,
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            '${song.titleFr} · ${fmtTime(song.duration)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.textTheme.labelSmall?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
