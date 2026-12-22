import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// Illustrations embarquées (voir tool/illustrazioni/).
abstract final class ArtPath {
  static String book(String id) => 'assets/art/libri/$id.webp';
  static String song(String id) => 'assets/art/canzoni/$id.webp';
  static String theme(String id) => 'assets/art/temi/$id.webp';
  static String scene(String id) => 'assets/art/scene/$id.webp';

  /// Paysage selon l'heure.
  static String sceneOfHour(int h) => scene(
    h >= 5 && h < 12 ? 'mattino' : (h >= 12 && h < 18 ? 'pomeriggio' : 'sera'),
  );
}

bool _still(BuildContext context) => MediaQuery.disableAnimationsOf(context);

/// Image d'illustration, décodée à la taille affichée ; rien si elle manque.
class Art extends StatelessWidget {
  final String path;
  final double? width;
  final double? height;
  final double radius;
  final Widget? fallback;
  const Art(
    this.path, {
    super.key,
    this.width,
    this.height,
    this.radius = 0,
    this.fallback,
  });

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.asset(
        path,
        width: width,
        height: height,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        cacheWidth: width == null || !width!.isFinite
            ? null
            : (width! * dpr).round(),
        errorBuilder: (_, _, _) =>
            fallback ??
            Container(
              width: width,
              height: height,
              color: Palette.terracotta.withValues(alpha: 0.15),
            ),
      ),
    );
  }
}

/// Enfonce légèrement son contenu sous le doigt.
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  const Pressable({super.key, required this.child, this.onTap});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    Widget w = Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down && !_still(context) ? 0.965 : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
    if (widget.onTap != null) {
      w = Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onTap!();
          },
          child: w,
        ),
      );
    }
    return w;
  }
}

/// Grande illustration qui se fond dans la page, avec un titre posé dessus.
/// [scroll] donne l'effet de profondeur au défilement.
class SceneHeader extends StatelessWidget {
  final String path;
  final double height;
  final ScrollController? scroll;
  final Widget child;
  const SceneHeader({
    super.key,
    required this.path,
    required this.child,
    this.height = 260,
    this.scroll,
  });

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).colorScheme.surface;
    final still = _still(context);
    final image = Art(path, width: double.infinity, height: height * 1.12);
    return SizedBox(
      height: height,
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            OverflowBox(
              maxHeight: height * 1.12,
              alignment: Alignment.topCenter,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: still ? 1 : 1.08, end: 1),
                duration: const Duration(milliseconds: 1400),
                curve: Curves.easeOutCubic,
                builder: (_, z, c) => Transform.scale(scale: z, child: c),
                child: scroll == null || still
                    ? image
                    : AnimatedBuilder(
                        animation: scroll!,
                        builder: (_, c) {
                          final o = scroll!.hasClients ? scroll!.offset : 0.0;
                          return Transform.translate(
                            offset: Offset(0, o.clamp(0.0, height) * 0.35),
                            child: c,
                          );
                        },
                        child: image,
                      ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    bg.withValues(alpha: 0),
                    bg.withValues(alpha: 0),
                    bg.withValues(alpha: 0.82),
                    bg,
                  ],
                  stops: const [0, 0.38, 0.74, 1],
                ),
              ),
            ),
            Align(alignment: Alignment.bottomLeft, child: child),
          ],
        ),
      ),
    );
  }
}

/// Anneau de progression qui se remplit en douceur.
class ProgressRing extends StatelessWidget {
  final double value;
  final double size;
  final double stroke;
  final Color? color;
  final Widget? child;
  const ProgressRing({
    super.key,
    required this.value,
    this.size = 56,
    this.stroke = 6,
    this.color,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
              duration: Duration(milliseconds: _still(context) ? 0 : 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => CircularProgressIndicator(
                value: v,
                strokeWidth: stroke,
                strokeCap: StrokeCap.round,
                color: color ?? c.primary,
                backgroundColor: c.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
          ),
          ?child,
        ],
      ),
    );
  }
}

/// Petites barres animées pendant l'écoute.
class EqualizerBars extends StatefulWidget {
  final bool playing;
  final Color color;
  const EqualizerBars({super.key, required this.playing, required this.color});

  @override
  State<EqualizerBars> createState() => _EqualizerBarsState();
}

class _EqualizerBarsState extends State<EqualizerBars>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  void _sync() {
    if (widget.playing && !_still(context)) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(EqualizerBars old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 26,
    height: 22,
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 4; i++)
            Container(
              width: 4.5,
              height: widget.playing
                  ? 6 +
                        16 *
                            (0.5 +
                                    0.5 *
                                        sin(
                                          2 *
                                              pi *
                                              (_c.value * (1 + i % 2) +
                                                  i * 0.27),
                                        ))
                                .abs()
                  : 5,
              decoration: BoxDecoration(
                color: widget.color,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Pluie de coriandoli par-dessus l'écran, pour fêter une réussite.
void celebrate(BuildContext context) {
  HapticFeedback.mediumImpact();
  if (_still(context)) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Confetti(
      onDone: () {
        entry.remove();
        entry.dispose();
      },
    ),
  );
  overlay.insert(entry);
}

/// Lance [celebrate] une fois à l'affichage.
class CelebrateOnce extends StatefulWidget {
  final bool when;
  final Widget child;
  const CelebrateOnce({super.key, this.when = true, required this.child});

  @override
  State<CelebrateOnce> createState() => _CelebrateOnceState();
}

class _CelebrateOnceState extends State<CelebrateOnce> {
  @override
  void initState() {
    super.initState();
    if (widget.when) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) celebrate(context);
      });
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Confetti extends StatefulWidget {
  final VoidCallback onDone;
  const _Confetti({required this.onDone});

  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<_Confetti>
    with SingleTickerProviderStateMixin {
  static const _colors = [
    Palette.terracotta,
    Palette.oliveLight,
    Palette.highlight,
    Color(0xFFE8A84C),
    Color(0xFF4F9A7A),
  ];
  final _rnd = Random();
  late final _bits = List.generate(
    70,
    (i) => (
      x: _rnd.nextDouble(),
      vx: (_rnd.nextDouble() - 0.5) * 0.5,
      delay: _rnd.nextDouble() * 0.25,
      size: 6 + _rnd.nextDouble() * 6,
      spin: (_rnd.nextDouble() - 0.5) * 14,
      color: _colors[i % _colors.length],
    ),
  );
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      size: Size.infinite,
      painter: _ConfettiPainter(_c, _bits),
    ),
  );
}

typedef _Bit = ({
  double x,
  double vx,
  double delay,
  double size,
  double spin,
  Color color,
});

class _ConfettiPainter extends CustomPainter {
  final Animation<double> a;
  final List<_Bit> bits;
  _ConfettiPainter(this.a, this.bits) : super(repaint: a);

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint();
    for (final b in bits) {
      final t = ((a.value - b.delay) / (1 - b.delay)).clamp(0.0, 1.0);
      if (t <= 0 || t >= 1) continue;
      p.color = b.color.withValues(alpha: t > 0.75 ? (1 - t) * 4 : 1);
      canvas
        ..save()
        ..translate(
          (b.x + b.vx * t) * s.width,
          -20 + (0.25 * t + 0.85 * t * t) * s.height,
        )
        ..rotate(b.spin * t)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: b.size,
              height: b.size * (0.35 + 0.65 * cos(b.spin * t * 1.7).abs()),
            ),
            const Radius.circular(2),
          ),
          p,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => false;
}
