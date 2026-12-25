import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../audio/reader_audio.dart';
import '../models.dart';
import '../premium/premium.dart';
import 'paywall_screen.dart';
import '../store.dart';
import '../ui/theme.dart';
import 'onboarding_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.visible = true});

  /// L'onglet reste monté en arrière-plan : on recalcule la taille de l'audio
  /// à chaque fois qu'il s'affiche.
  final bool visible;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int? _cache;

  @override
  void initState() {
    super.initState();
    _refreshCache();
  }

  @override
  void didUpdateWidget(SettingsScreen old) {
    super.didUpdateWidget(old);
    if (widget.visible && !old.visible) _refreshCache();
  }

  Future<void> _refreshCache() async {
    final n = await ReaderAudio.cacheBytes();
    if (mounted) setState(() => _cache = n);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppStore>();
    final t = Theme.of(context);
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 20),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'Réglages',
              style: TextStyle(
                fontFamily: readingFont,
                fontSize: 28,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Consumer<PremiumService>(
            builder: (context, prem, _) => ListTile(
              leading: Icon(
                Icons.workspace_premium,
                color: prem.isPremium
                    ? Theme.of(context).colorScheme.secondary
                    : Theme.of(context).colorScheme.primary,
              ),
              title: Text(
                prem.isPremium ? 'Version complète activée' : 'Version démo',
              ),
              subtitle: Text(
                prem.isPremium
                    ? 'Merci ! Tout est débloqué sur cet appareil.'
                    : 'Version complète : ${prem.price}, une seule fois',
              ),
              trailing: prem.isPremium
                  ? null
                  : TextButton(
                      onPressed: prem.busy ? null : prem.restore,
                      child: const Text('Restaurer'),
                    ),
              onTap: prem.isPremium ? null : () => showPaywall(context),
            ),
          ),
          ListTile(
            title: const Text('Mon niveau'),
            subtitle: Text(levelDescriptions[s.level] ?? ''),
            trailing: DropdownButton<String>(
              value: s.level,
              underline: const SizedBox(),
              items: [
                for (final l in levels)
                  DropdownMenuItem(value: l, child: LevelBadge(l)),
              ],
              onChanged: (v) => s.update((x) => x.level = v!),
            ),
          ),
          ListTile(
            title: const Text('Objectif quotidien'),
            trailing: DropdownButton<int>(
              value: s.dailyGoalMinutes,
              underline: const SizedBox(),
              items: [
                for (final m in [5, 10, 15, 20, 30])
                  DropdownMenuItem(value: m, child: Text('$m min')),
              ],
              onChanged: (v) => s.update((x) => x.dailyGoalMinutes = v!),
            ),
          ),
          ListTile(
            title: const Text('Apparence'),
            trailing: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: ThemeMode.system,
                  tooltip: 'Comme le téléphone',
                  icon: Icon(Icons.brightness_auto),
                ),
                ButtonSegment(
                  value: ThemeMode.light,
                  tooltip: 'Clair',
                  icon: Icon(Icons.light_mode),
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  tooltip: 'Sombre',
                  icon: Icon(Icons.dark_mode),
                ),
              ],
              selected: {s.themeMode},
              onSelectionChanged: (v) => s.update((x) => x.themeMode = v.first),
            ),
          ),
          const Divider(height: 32),
          ListTile(
            leading: const Icon(Icons.graphic_eq),
            title: const Text('Audio téléchargé'),
            subtitle: Text(
              _cache == null
                  ? '…'
                  : '${(_cache! / 1e6).toStringAsFixed(1)} Mo — les textes déjà écoutés se réécoutent hors ligne',
            ),
            trailing: TextButton(
              onPressed: () async {
                await ReaderAudio.clearCache();
                _refreshCache();
              },
              child: const Text('Vider'),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Confidentialité'),
            subtitle: const Text('leggendo.fr/confidentialite'),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: () => _openPrivacy(context),
          ),
          // Android seulement : Apple interdit les codes de déblocage.
          if (defaultTargetPlatform == TargetPlatform.android &&
              !context.watch<PremiumService>().isPremium)
            ListTile(
              leading: const Icon(Icons.key_outlined),
              title: const Text('Code d\'accès'),
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => const _CodeDialog(),
              ),
            ),
          const Divider(height: 32),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'Sans compte ni publicité. La démo contient les textes A1 et un aperçu du reste ; '
              'la version complète débloque tout en un seul achat. Vos progrès et vos mots restent sur cet appareil.\nleggendo.fr',
              style: t.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _openPrivacy(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final uri = Uri.parse('https://leggendo.fr/confidentialite');
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Page à consulter : leggendo.fr/confidentialite'),
      ),
    );
  }
}

class _CodeDialog extends StatefulWidget {
  const _CodeDialog();

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _code = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _submit() {
    if (context.read<PremiumService>().redeemCode(_code.text)) {
      Navigator.pop(context);
    } else {
      setState(() => _error = 'Ce code n\'est pas valable.');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Code d\'accès'),
    content: TextField(
      controller: _code,
      autofocus: true,
      autocorrect: false,
      enableSuggestions: false,
      textCapitalization: TextCapitalization.characters,
      decoration: InputDecoration(labelText: 'Code', errorText: _error),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Valider')),
    ],
  );
}
