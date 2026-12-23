import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../store.dart';
import '../ui/art.dart';
import '../ui/theme.dart';

const levelDescriptions = {
  'A1': 'Je débute : quelques mots, des phrases simples.',
  'A2': 'Je comprends des textes courts du quotidien.',
  'B1': 'Je suis une histoire si la langue reste claire.',
  'B2': 'Je lis des articles et des récits sans trop d\'effort.',
  'C1': 'Je lis presque tout, je cherche la nuance.',
  'C2': 'Je veux de la littérature, texte authentique.',
};

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  String _level = 'A1';
  int _goal = 10;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      body: MediaQuery.removePadding(
        context: context,
        removeTop: true,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            SceneHeader(
              path: ArtPath.scene('benvenuti'),
              height: 300,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  'Benvenuti!',
                  style: TextStyle(
                    fontFamily: readingFont,
                    fontSize: 36,
                    fontWeight: FontWeight.w700,
                    color: t.colorScheme.primary,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Apprenez l\'italien en lisant : touchez un mot pour sa traduction, '
                    'écoutez chaque phrase, gardez les mots qui comptent.',
                    style: t.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 28),
                  Text('Votre niveau', style: t.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  for (final l in levels)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _Choice(
                        selected: _level == l,
                        onTap: () => setState(() => _level = l),
                        leading: LevelBadge(l),
                        label: levelDescriptions[l]!,
                      ),
                    ),
                  const SizedBox(height: 20),
                  Text('Objectif quotidien', style: t.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: 5, label: Text('5 min')),
                      ButtonSegment(value: 10, label: Text('10 min')),
                      ButtonSegment(value: 20, label: Text('20 min')),
                    ],
                    selected: {_goal},
                    onSelectionChanged: (s) => setState(() => _goal = s.first),
                  ),
                  const SizedBox(height: 32),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: () => context.read<AppStore>().update((s) {
                      s.level = _level;
                      s.dailyGoalMinutes = _goal;
                      s.onboarded = true;
                    }),
                    child: const Text('Cominciamo'),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Vous commencez avec la démo : tous les textes A1 et un aperçu du reste. '
                    'La version complète se débloque en un seul achat, sans abonnement. '
                    'Sans compte ni publicité. Vos progrès restent sur cet appareil.',
                    textAlign: TextAlign.center,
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

class _Choice extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final Widget leading;
  final String label;
  const _Choice({
    required this.selected,
    required this.onTap,
    required this.leading,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? c.primary : c.outlineVariant,
              width: selected ? 2 : 1,
            ),
            color: selected ? c.primary.withValues(alpha: 0.06) : null,
          ),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 12),
              Expanded(child: Text(label)),
              if (selected)
                Icon(Icons.check_circle, color: c.primary, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
