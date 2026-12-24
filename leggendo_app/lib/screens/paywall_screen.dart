import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../premium/premium.dart';
import '../ui/art.dart';
import '../ui/theme.dart';

/// Raison qui a mené à la page Premium : le titre parle de ce que l'on voulait faire.
enum PaywallReason {
  general,
  text,
  chapter,
  words,
  studioVoice,
  learn,
  dictionary,
  song,
}

Future<void> showPaywall(
  BuildContext context, [
  PaywallReason reason = PaywallReason.general,
]) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => PaywallScreen(reason: reason),
    ),
  );
}

class PaywallScreen extends StatefulWidget {
  final PaywallReason reason;
  const PaywallScreen({super.key, this.reason = PaywallReason.general});

  @override
  State<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends State<PaywallScreen> {
  @override
  void initState() {
    super.initState();
    // app lancée hors ligne : on retente de joindre le store
    context.read<PremiumService>().connect();
  }

  static const _headline = {
    PaywallReason.general: 'Tutto Leggendo, per sempre',
    PaywallReason.text: 'Ce texte est dans la version complète',
    PaywallReason.chapter: 'La suite de ce livre est dans la version complète',
    PaywallReason.words: 'Gardez tous vos mots',
    PaywallReason.studioVoice: 'Écoutez chaque texte avec la voix italienne',
    PaywallReason.learn: 'Débloquez tous les parcours de vocabulaire',
    PaywallReason.dictionary: 'Dictionnaire illimité',
    PaywallReason.song: 'Toutes les chansons CantaLingua',
  };

  @override
  Widget build(BuildContext context) {
    final prem = context.watch<PremiumService>();
    final t = Theme.of(context);
    if (prem.isPremium) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('🎉', style: TextStyle(fontSize: 64)),
              const SizedBox(height: 12),
              Text(
                'Grazie!',
                style: TextStyle(
                  fontFamily: readingFont,
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text('Tout Leggendo est débloqué sur cet appareil.'),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Continuer'),
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Fermer',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          children: [
            Art(
              ArtPath.scene('pomeriggio'),
              width: double.infinity,
              height: 150,
              radius: 18,
            ),
            const SizedBox(height: 18),
            Text(
              'Leggendo · version complète',
              style: t.textTheme.labelLarge?.copyWith(
                color: t.colorScheme.primary,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _headline[widget.reason]!,
              style: TextStyle(
                fontFamily: readingFont,
                fontSize: 28,
                height: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 22),
            const _Feature(
              Icons.auto_stories,
              'Les 466 textes, du A1 au C2',
              'Récits, dialogues, poésie, giallo, SF… sur tous les thèmes.',
            ),
            const _Feature(
              Icons.menu_book,
              '16 classiques italiens et contes',
              'Pinocchio, Mattia Pascal et Rosso Malpelo en entier, des extraits de Dante, '
                  'Machiavelli et Perodi, et dix contes adaptés aux débutants.',
            ),
            const _Feature(
              Icons.record_voice_over,
              'Voix italienne sur tous les textes',
              'Voix de synthèse naturelle, mot suivi en direct. Un texte déjà écouté se '
                  'réécoute hors ligne.',
            ),
            const _Feature(
              Icons.music_note,
              'Les 20 chansons CantaLingua',
              'Karaoké avec traduction et paroles à trous.',
            ),
            const _Feature(
              Icons.style,
              'Impara : flashcards intelligentes',
              'Parcours de vocabulaire par niveau et par thème, répétition espacée, '
                  'écoute, phrases à trous, production écrite.',
            ),
            const _Feature(
              Icons.translate,
              'Dizionario et conjugaisons',
              '11 000 mots expliqués, 2 500 verbes conjugués aux temps essentiels.',
            ),
            const _Feature(
              Icons.star,
              'Mots gardés illimités',
              'En lisant, touchez l\'étoile d\'un mot : il devient une carte à réviser.',
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: t.colorScheme.primary.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Text(
                    prem.price,
                    style: TextStyle(
                      fontFamily: readingFont,
                      fontSize: 34,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Text('une seule fois · à vie · sans abonnement'),
                  const SizedBox(height: 10),
                  Text(
                    'La démo reste à vous : textes A1, ${Access.samplesPerLevel} textes par niveau '
                    'supérieur, ${Access.freeChapters} chapitres par livre, ${Access.freeSongs} chansons, '
                    'vocabulaire de base, voyages et cuisine.',
                    textAlign: TextAlign.center,
                    style: t.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
              onPressed: prem.busy ? null : prem.buy,
              child: prem.busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : Text('Débloquer pour ${prem.price}'),
            ),
            if (prem.error != null) ...[
              const SizedBox(height: 10),
              Text(
                prem.error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: t.colorScheme.error),
              ),
            ],
            if (prem.notice != null) ...[
              const SizedBox(height: 10),
              Text(prem.notice!, textAlign: TextAlign.center),
            ],
            const SizedBox(height: 6),
            TextButton(
              onPressed: prem.busy ? null : prem.restore,
              child: const Text('Restaurer un achat'),
            ),
            Text(
              'Paiement unique via votre compte App Store ou Google Play. Pas de compte Leggendo, '
              'pas de publicité. Le site leggendo.fr reste gratuit.',
              textAlign: TextAlign.center,
              style: t.textTheme.bodySmall,
            ),
            if (kDebugMode) ...[
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: prem.debugToggle,
                child: const Text('[debug] Simuler l\'achat'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  const _Feature(this.icon, this.title, this.subtitle);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: c.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 22, color: c.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 2),
                Text(subtitle, style: TextStyle(color: c.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
