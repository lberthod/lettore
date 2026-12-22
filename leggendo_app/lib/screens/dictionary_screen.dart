import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../dictionary/dictionary_repo.dart';
import '../dictionary/entry_card.dart';
import '../premium/premium.dart';
import '../ui/theme.dart';
import 'paywall_screen.dart';

/// Dizionario : recherche instantanée (italien, formes fléchies, français),
/// puis fiche du mot.
class DictionaryScreen extends StatefulWidget {
  final DictionaryRepo? repo;
  final String? initialQuery;
  const DictionaryScreen({super.key, this.repo, this.initialQuery});

  @override
  State<DictionaryScreen> createState() => _DictionaryScreenState();
}

class _DictionaryScreenState extends State<DictionaryScreen> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.initialQuery,
  );
  List<DictSearchHit> _hits = const [];
  bool _searching = false;
  int _token = 0;
  Timer? _debounce;
  Map<String, dynamic>? _meta;

  /// Fiches gratuites restantes aujourd'hui (null en Premium).
  int? _left;

  DictionaryRepo get _repo => widget.repo ?? DictionaryRepo.instance;

  @override
  void initState() {
    super.initState();
    _repo.warmUp();
    _refreshLeft();
    _repo.meta().then((m) {
      if (mounted) setState(() => _meta = m);
    });
    if ((widget.initialQuery ?? '').isNotEmpty) _run(widget.initialQuery!);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 90), () => _run(q));
    setState(() {});
  }

  Future<void> _run(String q) async {
    final token = ++_token;
    if (q.trim().isEmpty) {
      setState(() {
        _hits = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    final hits = await _repo.search(q);
    if (!mounted || token != _token) return;
    setState(() {
      _hits = hits;
      _searching = false;
    });
  }

  bool get _premium => context.read<Access?>()?.premium ?? true;

  Future<void> _refreshLeft() async {
    if (_premium) return;
    final n = await DailyQuota.dictionaryLookupsLeft();
    if (mounted) setState(() => _left = n);
  }

  /// Seule l'ouverture d'une fiche compte ; chercher est libre.
  Future<void> _open(String lemma) async {
    FocusScope.of(context).unfocus();
    final ok = await DailyQuota.consumeDictionaryLookup(premium: _premium);
    if (!mounted) return;
    if (!ok) {
      showPaywall(context, PaywallReason.dictionary);
      return;
    }
    _refreshLeft();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DictionaryWordScreen(form: lemma, repo: widget.repo),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final q = _ctrl.text.trim();
    return Scaffold(
      appBar: AppBar(title: const Text('Dizionario')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _ctrl,
              onChanged: _onChanged,
              onSubmitted: (v) {
                if (_hits.isNotEmpty) _open(_hits.first.lemma);
              },
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Cerca una parola… (ou un mot français)',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: q.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Effacer',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _ctrl.clear();
                          _onChanged('');
                        },
                      ),
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          if (_left case final n?)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: Text(
                n == 0
                    ? 'Plus de fiche gratuite aujourd\'hui'
                    : '$n fiche${n > 1 ? 's' : ''} gratuite${n > 1 ? 's' : ''} aujourd\'hui',
                style: t.textTheme.labelMedium?.copyWith(
                  color: t.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (_searching)
            const LinearProgressIndicator(minHeight: 2)
          else
            const SizedBox(height: 2),
          Expanded(
            child: q.isEmpty
                ? _Intro(meta: _meta)
                : _hits.isEmpty && !_searching
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'Aucun résultat pour « $q ».',
                        style: t.textTheme.bodyLarge,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.separated(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: _hits.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, indent: 20, endIndent: 20),
                    itemBuilder: (_, i) =>
                        _HitTile(_hits[i], onTap: () => _open(_hits[i].lemma)),
                  ),
          ),
        ],
      ),
    );
  }
}

class _HitTile extends StatelessWidget {
  final DictSearchHit hit;
  final VoidCallback onTap;
  const _HitTile(this.hit, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final muted = t.colorScheme.onSurfaceVariant;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      onTap: onTap,
      title: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: hit.lemma,
              style: TextStyle(
                fontFamily: readingFont,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (hit.viaForm != null)
              TextSpan(
                text: '   ← ${hit.viaForm}',
                style: t.textTheme.bodySmall?.copyWith(color: muted),
              ),
          ],
        ),
      ),
      subtitle: Text(
        hit.fr,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: muted),
      ),
      trailing: hit.isVerb
          ? Tooltip(
              message: 'Verbe',
              child: Text(
                'v.',
                style: TextStyle(
                  fontFamily: readingFont,
                  fontStyle: FontStyle.italic,
                  color: Theme.of(context).colorScheme.secondary,
                ),
              ),
            )
          : null,
    );
  }
}

class _Intro extends StatelessWidget {
  final Map<String, dynamic>? meta;
  const _Intro({required this.meta});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final muted = t.colorScheme.onSurfaceVariant;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
      children: [
        Icon(Icons.menu_book_outlined, size: 44, color: t.colorScheme.primary),
        const SizedBox(height: 14),
        Text(
          'Dictionnaire italien → français',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: readingFont,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Tapez un mot italien, même conjugué ou accordé (« andavo », '
          '« belle », « l\'acqua »), ou un mot français.',
          textAlign: TextAlign.center,
          style: t.textTheme.bodyMedium?.copyWith(color: muted),
        ),
        if (meta != null) ...[
          const SizedBox(height: 20),
          Text(
            '${meta!['lemmaCount']} mots · ${meta!['conjugatedVerbCount']} '
            'verbes conjugués · ${meta!['indexedFormCount']} formes reconnues',
            textAlign: TextAlign.center,
            style: t.textTheme.labelSmall?.copyWith(color: muted),
          ),
        ],
      ],
    );
  }
}

/// Fiche d'un mot en pleine page.
class DictionaryWordScreen extends StatelessWidget {
  final String form;
  final DictionaryRepo? repo;
  const DictionaryWordScreen({super.key, required this.form, this.repo});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dizionario')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 32),
          child: DictionaryEntryCard(form: form, repo: repo),
        ),
      ),
    );
  }
}
