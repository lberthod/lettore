import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../content_repo.dart';
import '../models.dart';
import '../store.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String? _level;
  String? _genre;
  String? _theme;
  bool _unreadOnly = false;
  String _query = '';
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _level = context.read<AppStore>().level;
      _initialized = true;
    }
  }

  static String _fold(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[àá]'), 'a')
      .replaceAll(RegExp('[èé]'), 'e')
      .replaceAll(RegExp('[ìí]'), 'i')
      .replaceAll(RegExp('[òó]'), 'o')
      .replaceAll(RegExp('[ùú]'), 'u');

  @override
  Widget build(BuildContext context) {
    final repo = context.read<ContentRepo>();
    final s = context.watch<AppStore>();
    final q = _fold(_query.trim());
    final list = repo.texts.where((t) {
      if (_level != null && t.level != _level) return false;
      if (_genre != null && t.genre != _genre) return false;
      if (_theme != null && t.theme != _theme) return false;
      if (_unreadOnly && s.progressOf(t.id)?.finished == true) return false;
      if (q.isNotEmpty && !_fold('${t.title} ${t.excerpt}').contains(q)) {
        return false;
      }
      return true;
    }).toList();

    return DefaultTabController(
      length: 2,
      child: SafeArea(
        child: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(text: 'Testi'),
                Tab(text: 'Classici'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(child: _filters(repo)),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        sliver: SliverToBoxAdapter(
                          child: Text(
                            '${list.length} texte${list.length > 1 ? 's' : ''}',
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        sliver: SliverList.separated(
                          itemCount: list.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, i) => TextTile(list[i]),
                        ),
                      ),
                    ],
                  ),
                  _BooksGrid(books: repo.books),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filters(ContentRepo repo) {
    final tax = repo.taxonomy;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            decoration: InputDecoration(
              hintText: 'Cerca un testo…',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Tous'),
                  selected: _level == null,
                  onSelected: (_) => setState(() => _level = null),
                ),
                for (final l in levels) ...[
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: Text(l),
                    selected: _level == l,
                    selectedColor: Palette.levelColors[l]!.withValues(
                      alpha: 0.2,
                    ),
                    onSelected: (_) =>
                        setState(() => _level = _level == l ? null : l),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FacetButton(
                  label: 'Genre',
                  value: tax.genre(_genre),
                  options: tax.genres,
                  onChanged: (v) => setState(() => _genre = v),
                ),
                const SizedBox(width: 6),
                _FacetButton(
                  label: 'Thème',
                  value: tax.theme(_theme),
                  options: tax.themes,
                  onChanged: (v) => setState(() => _theme = v),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  label: const Text('Non lus'),
                  selected: _unreadOnly,
                  onSelected: (v) => setState(() => _unreadOnly = v),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FacetButton extends StatelessWidget {
  final String label;
  final Facet? value;
  final List<Facet> options;
  final ValueChanged<String?> onChanged;
  const _FacetButton({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InputChip(
      label: Text(value == null ? label : '${value!.icon} ${value!.name}'),
      selected: value != null,
      onDeleted: value == null ? null : () => onChanged(null),
      onPressed: () async {
        final picked = await showModalBottomSheet<String>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (ctx) => SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.7,
              ),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final o in options)
                    ListTile(
                      leading: Text(
                        o.icon,
                        style: const TextStyle(fontSize: 22),
                      ),
                      title: Text(o.name),
                      selected: o.id == value?.id,
                      onTap: () => Navigator.pop(ctx, o.id),
                    ),
                ],
              ),
            ),
          ),
        );
        if (picked != null) onChanged(picked);
      },
    );
  }
}

class _BooksGrid extends StatelessWidget {
  final List<Book> books;
  const _BooksGrid({required this.books});

  @override
  Widget build(BuildContext context) {
    final sorted = [...books]
      ..sort(
        (a, b) => levels.indexOf(a.level).compareTo(levels.indexOf(b.level)),
      );
    return GridView.builder(
      padding: const EdgeInsets.all(20),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 125,
        mainAxisSpacing: 18,
        crossAxisSpacing: 16,
        childAspectRatio: 0.56,
      ),
      itemCount: sorted.length,
      itemBuilder: (_, i) => BookCover(sorted[i], width: double.infinity),
    );
  }
}
