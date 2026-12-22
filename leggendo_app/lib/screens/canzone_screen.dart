import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';

import '../audio/reader_audio.dart';
import '../canzoni/canzoni.dart';
import '../ui/art.dart';
import '../ui/theme.dart';

/// Lecteur CantaLingua : karaoké (ligne et mot surlignés, traduction,
/// boucle sur une ligne, ralenti) et paroles à trous.
class CanzoneScreen extends StatefulWidget {
  final Song song;
  const CanzoneScreen({super.key, required this.song});

  @override
  State<CanzoneScreen> createState() => _CanzoneScreenState();
}

class _CanzoneScreenState extends State<CanzoneScreen> {
  final _player = AudioPlayer();
  StreamSubscription? _posSub;
  StreamSubscription? _stateSub;
  late final List<GlobalKey> _lineKeys;
  late final List<int> _gaps;
  late final List<TextEditingController> _answers;

  bool _loading = true;
  String? _error;
  double _t = 0;
  bool _playing = false;
  bool _trous = false;
  bool _showFr = true;
  bool _slow = false;
  bool _pauseEachLine = false;
  bool _checked = false;
  int _loop = -1;
  // Première ligne dont la fin doit encore déclencher une pause.
  int _pauseFrom = 0;
  bool _pauseBeforeTrous = false;
  int _lastActive = -1;

  Song get s => widget.song;

  @override
  void initState() {
    super.initState();
    _lineKeys = List.generate(s.lines.length, (_) => GlobalKey());
    _gaps = [for (final l in s.lines) pickGap(l, s.vocab)];
    _answers = List.generate(s.lines.length, (_) => TextEditingController());
    _posSub = _player.positionStream.listen(_onPosition);
    _stateSub = _player.playerStateStream.listen((st) {
      if (!mounted) return;
      if (st.processingState == ProcessingState.completed) {
        context.read<CanzoniRepo>().markListened(s.id);
        _player.pause();
        _player.seek(Duration.zero);
        _pauseFrom = 0;
      }
      if (st.playing != _playing) keepAwake(st.playing);
      setState(() => _playing = st.playing);
    });
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final path = await CanzoniRepo.localAudio(s);
      await _player.setFilePath(path);
      if (mounted) setState(() => _loading = false);
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Audio indisponible. Vérifiez votre connexion.';
        });
      }
    }
  }

  int get _active {
    var idx = -1;
    for (var i = 0; i < s.lines.length; i++) {
      if (s.lines[i].start <= _t + 0.05) {
        idx = i;
      } else {
        break;
      }
    }
    if (idx >= 0 &&
        _t > s.lines[idx].end + 1.5 &&
        (idx + 1 >= s.lines.length || _t < s.lines[idx + 1].start - 0.4)) {
      return -1;
    }
    return idx;
  }

  // Fin de ligne pour la pause : juste avant la ligne suivante quand les deux
  // s'enchaînent sans silence. La position n'arrive que toutes les ~125 ms.
  double _pauseTime(int i) {
    final l = s.lines[i];
    final end = l.end + 0.15;
    if (i + 1 >= s.lines.length) return end;
    final beforeNext = s.lines[i + 1].start - 0.15;
    final t = end < beforeNext ? end : beforeNext;
    return t > l.start + 0.3 ? t : l.start + 0.3;
  }

  void _onPosition(Duration d) {
    if (!mounted) return;
    final before = _t;
    _t = d.inMilliseconds / 1000;
    if (_loop >= 0) {
      final l = s.lines[_loop];
      if (_t > l.end + 0.35 || _t < l.start - 1.5) _seekTo(l.start - 0.25);
    } else if (_pauseEachLine) {
      // Un écart de plus d'une seconde est un déplacement, pas une lecture.
      for (var i = _pauseFrom; i < s.lines.length && _t - before < 1; i++) {
        final p = _pauseTime(i);
        if (before < p && _t >= p) {
          _pauseFrom = i + 1;
          _player.pause();
          break;
        }
      }
    }
    if (_t > s.duration * 0.85) context.read<CanzoniRepo>().markListened(s.id);
    final a = _active;
    if (a != _lastActive && a >= 0) {
      _lastActive = a;
      final ctx = _lineKeys[a].currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.35,
          duration: const Duration(milliseconds: 300),
        );
      }
    }
    setState(() {});
  }

  void _seekTo(double sec) =>
      _player.seek(Duration(milliseconds: (sec < 0 ? 0 : sec * 1000).round()));

  void _playLine(int i) {
    _pauseFrom = i;
    _seekTo(s.lines[i].start - 0.25);
    if (!_player.playing) _player.play();
  }

  void _toggleLoop(int i) {
    setState(() => _loop = _loop == i ? -1 : i);
    if (_loop >= 0) _playLine(i);
  }

  bool _isRight(int i) =>
      _gaps[i] < 0 ||
      normWord(_answers[i].text.trim()) ==
          normWord(s.lines[i].words[_gaps[i]].w);

  int get _gapCount => _gaps.where((g) => g >= 0).length;
  int get _score {
    if (_gapCount == 0) return 0;
    var ok = 0;
    for (var i = 0; i < _gaps.length; i++) {
      if (_gaps[i] >= 0 && _isRight(i)) ok++;
    }
    return (100 * ok / _gapCount).round();
  }

  void _setTrous(bool v) {
    setState(() {
      if (v && !_trous) _pauseBeforeTrous = _pauseEachLine;
      if (!v && _trous) _pauseEachLine = _pauseBeforeTrous;
      _trous = v;
      _checked = false;
      for (final c in _answers) {
        c.clear();
      }
      if (v) _pauseEachLine = true;
    });
  }

  void _check() {
    FocusScope.of(context).unfocus();
    setState(() => _checked = true);
    if (_score >= 80) celebrate(context);
    context.read<CanzoniRepo>().recordScore(s.id, _score);
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _stateSub?.cancel();
    _player.dispose();
    if (_playing) keepAwake(false);
    for (final c in _answers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final active = _active;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.title, style: TextStyle(fontFamily: readingFont)),
      ),
      body: Column(
        children: [
          _playerBar(t),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: false,
                  label: Text('Karaoké'),
                  icon: Icon(Icons.mic_none),
                ),
                ButtonSegment(
                  value: true,
                  label: Text('À trous'),
                  icon: Icon(Icons.edit_outlined),
                ),
              ],
              selected: {_trous},
              onSelectionChanged: (v) => _setTrous(v.first),
            ),
          ),
          Wrap(
            spacing: 6,
            alignment: WrapAlignment.center,
            children: [
              FilterChip(
                label: const Text('Traduction'),
                selected: _showFr,
                onSelected: (v) => setState(() => _showFr = v),
              ),
              FilterChip(
                label: const Text('Ralenti'),
                selected: _slow,
                onSelected: (v) {
                  setState(() => _slow = v);
                  _player.setSpeed(v ? 0.8 : 1);
                },
              ),
              FilterChip(
                label: const Text('Pause par ligne'),
                selected: _pauseEachLine,
                onSelected: (v) => setState(() => _pauseEachLine = v),
              ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 32),
              children: [
                for (var i = 0; i < s.lines.length; i++) _line(t, i, active),
                if (_trous) _checkBox(t),
                _vocab(t),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _playerBar(ThemeData t) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Row(
        children: [
          Hero(
            tag: 'song-${s.id}',
            child: Stack(
              alignment: Alignment.center,
              children: [
                Art(ArtPath.song(s.id), width: 64, height: 64, radius: 14),
                if (_playing)
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: EqualizerBars(
                      playing: _playing,
                      color: Colors.white,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
            )
          else
            IconButton.filled(
              tooltip: _error != null
                  ? 'Réessayer'
                  : _playing
                  ? 'Pause'
                  : 'Écouter la chanson',
              iconSize: 30,
              onPressed: _error != null
                  ? _load
                  : () => _playing ? _player.pause() : _player.play(),
              icon: Icon(
                _error != null
                    ? Icons.refresh
                    : _playing
                    ? Icons.pause
                    : Icons.play_arrow,
              ),
            ),
          Expanded(
            child: _error != null
                ? Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text(
                      _error!,
                      style: TextStyle(color: t.colorScheme.error),
                    ),
                  )
                : Slider(
                    value: _t.clamp(0, s.duration),
                    max: s.duration,
                    onChanged: _loading
                        ? null
                        : (v) {
                            _pauseFrom = 0;
                            _seekTo(v);
                          },
                  ),
          ),
          Text(
            '${fmtTime(_t)} / ${fmtTime(s.duration)}',
            style: t.textTheme.labelSmall?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _line(ThemeData t, int i, int active) {
    final line = s.lines[i];
    final isActive = i == active;
    final past = active > i;
    final base = TextStyle(
      fontFamily: readingFont,
      fontSize: 19,
      height: 1.5,
      color: past ? t.colorScheme.onSurfaceVariant : t.colorScheme.onSurface,
    );
    final hl = t.colorScheme.primary;
    final words = <Widget>[];
    for (var j = 0; j < line.words.length; j++) {
      final w = line.words[j];
      if (_trous && j == _gaps[i]) {
        final right = _isRight(i);
        words.add(
          SizedBox(
            width: 14.0 * (w.w.length < 4 ? 4 : w.w.length),
            child: TextField(
              controller: _answers[i],
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.none,
              style: base.copyWith(fontSize: 17),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 4,
                ),
                hintText:
                    '${w.w.replaceAll(RegExp(r"[^\p{L}']", unicode: true), '').characters.first}…',
                filled: true,
                fillColor: _checked
                    ? (right ? Colors.green : t.colorScheme.error).withValues(
                        alpha: 0.12,
                      )
                    : hl.withValues(alpha: 0.07),
              ),
              onSubmitted: (_) =>
                  _playLine((i + 1).clamp(0, s.lines.length - 1)),
            ),
          ),
        );
        if (_checked && !right) {
          words.add(
            Text(
              ' ${w.w}',
              style: base.copyWith(
                color: Colors.green.shade700,
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
          );
        }
        words.add(Text(' ', style: base));
      } else {
        final sung = isActive && _t >= w.s;
        final now = isActive && _t >= w.s && _t < w.e;
        words.add(
          Text(
            '${w.w} ',
            style: base.copyWith(
              color: sung ? hl : null,
              decoration: now ? TextDecoration.underline : null,
              decorationColor: hl,
            ),
          ),
        );
      }
    }
    return Container(
      key: _lineKeys[i],
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: isActive ? hl.withValues(alpha: 0.09) : null,
        borderRadius: BorderRadius.circular(12),
        border: _loop == i
            ? Border.all(color: hl.withValues(alpha: 0.6), width: 1.5)
            : null,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _loading || _error != null ? null : () => _playLine(i),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 2, 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: words,
                    ),
                    if (_showFr)
                      Text(
                        line.fr,
                        style: t.textTheme.bodySmall?.copyWith(
                          color: t.colorScheme.secondary,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: _loop == i
                    ? 'Arrêter la boucle'
                    : 'Répéter cette ligne',
                visualDensity: VisualDensity.compact,
                isSelected: _loop == i,
                onPressed: _loading || _error != null
                    ? null
                    : () => _toggleLoop(i),
                icon: const Icon(Icons.repeat, size: 20),
                selectedIcon: Icon(Icons.repeat_on, size: 20, color: hl),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _checkBox(ThemeData t) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        children: [
          if (_checked)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Score : $_score % ($_gapCount mots)',
                style: t.textTheme.titleMedium,
              ),
            ),
          FilledButton(
            onPressed: _checked ? () => _setTrous(true) : _check,
            child: Text(_checked ? 'Recommencer' : 'Vérifier mes réponses'),
          ),
        ],
      ),
    );
  }

  Widget _vocab(ThemeData t) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 20, 8, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Vocabulaire',
            style: t.textTheme.titleMedium?.copyWith(fontFamily: readingFont),
          ),
          const SizedBox(height: 6),
          for (final v in s.vocab)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: v.$1,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: t.colorScheme.primary,
                      ),
                    ),
                    TextSpan(text: '  ${v.$2}'),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 14),
          Text(
            'Grammaire',
            style: t.textTheme.titleMedium?.copyWith(fontFamily: readingFont),
          ),
          const SizedBox(height: 6),
          Text(s.grammar),
        ],
      ),
    );
  }
}
