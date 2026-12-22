import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../canzoni/canzoni.dart';
import '../premium/premium.dart';
import '../ui/theme.dart';
import 'canzone_screen.dart';
import 'paywall_screen.dart';

/// Ouvre une chanson, ou la page Premium si elle n'est pas offerte.
void openSong(BuildContext context, Song s) {
  if (!context.read<Access>().canPlaySong(s.n)) {
    showPaywall(context, PaywallReason.song);
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => CanzoneScreen(song: s)),
  );
}

class CanzoniScreen extends StatelessWidget {
  const CanzoniScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<CanzoniRepo>();
    final access = context.watch<Access>();
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('CantaLingua')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
            child: Text(
              'Vingt chansons simples et lentes pour apprendre en chantant. '
              'Karaoké avec traduction, puis paroles à trous pour vous tester.',
              style: t.textTheme.bodyMedium?.copyWith(
                color: t.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (repo.songs.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('Aucune chanson pour l’instant.')),
            ),
          for (final s in repo.songs)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: t.colorScheme.primary.withValues(alpha: 0.12),
                    child: Text(
                      '${s.n}',
                      style: TextStyle(
                        color: t.colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  title: Text(
                    s.title,
                    style: TextStyle(
                      fontFamily: readingFont,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(_subtitle(s, repo.progressOf(s.id))),
                  trailing: access.canPlaySong(s.n)
                      ? LevelBadge(s.level, small: true)
                      : const Icon(Icons.lock_outline, size: 20),
                  onTap: () => openSong(context, s),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static String _subtitle(Song s, SongProgress p) {
    final parts = [s.titleFr, fmtTime(s.duration)];
    if (p.best != null) {
      parts.add('★ ${p.best} %');
    } else if (p.listened) {
      parts.add('♪ écoutée');
    }
    return parts.join(' · ');
  }
}
