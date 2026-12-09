import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Motion system (owner, 2026-12-09: "full package"). One curve family, a few durations, and widgets that every
/// screen reuses: page transitions, view switches, staggered entrances, rolling dot numerals, springy presses,
/// a pulsing "now" and a dot loader. Everything turns still when Android's "Remove animations" is on.
class Motion {
  static const fast = Duration(milliseconds: 180), base = Duration(milliseconds: 340), slow = Duration(milliseconds: 560);

  /// Emphasized deceleration (the toggle's curve): quick start, long soft landing.
  static const ease = Cubic(0.2, 0, 0, 1);

  /// A spring that overshoots a little and settles: for presses and things that pop in.
  static const spring = Cubic(0.34, 1.56, 0.64, 1);

  /// Endless animations (pulse, loader) stop in widget tests, whose fixed pumps would catch them at a random frame.
  static final loops = !Platform.environment.containsKey('FLUTTER_TEST');

  /// Android's "Remove animations" (accessibility) is on.
  static bool off(BuildContext c) => MediaQuery.maybeDisableAnimationsOf(c) ?? false;
}

/// Screens slide in from the right over a fading-in start while the screen below drifts left (parallax).
class DotPageTransitions extends PageTransitionsBuilder {
  const DotPageTransitions();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 420);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 320);

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation,
      Widget child) {
    if (Motion.off(context)) return child;
    final inA = CurvedAnimation(parent: animation, curve: Motion.ease, reverseCurve: Motion.ease.flipped);
    final outA = CurvedAnimation(parent: secondaryAnimation, curve: Motion.ease, reverseCurve: Motion.ease.flipped);
    return SlideTransition(
      position: Tween(begin: Offset.zero, end: const Offset(-.18, 0)).animate(outA),
      child: SlideTransition(
        position: Tween(begin: const Offset(.12, 0), end: Offset.zero).animate(inA),
        child: FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: const Interval(0, .6, curve: Curves.easeOut)),
          child: ScaleTransition(scale: Tween(begin: .97, end: 1.0).animate(inA), child: child),
        ),
      ),
    );
  }
}

/// Switches the calendar views: [dir] -1 / 1 slides to the previous / next period, 0 zooms between views
/// ([zoom] 1 = deeper, e.g. year → month; -1 = back out).
class ViewSwitcher extends StatelessWidget {
  const ViewSwitcher({super.key, required this.child, required this.dir, this.zoom = 0});
  final Widget child;
  final int dir, zoom;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: Motion.off(context) ? Duration.zero : Motion.base,
        reverseDuration: Motion.off(context) ? Duration.zero : Motion.fast * 1.4,
        switchInCurve: Motion.ease,
        switchOutCurve: Curves.easeIn,
        layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
        transitionBuilder: (c, a) {
          final incoming = c.key == child.key;
          // The old view is gone in the first half, the new one fades in after a beat: never two grids on top.
          final fade = CurvedAnimation(parent: a, curve: incoming ? const Interval(.3, 1, curve: Curves.easeOut) : const Interval(.5, 1));
          if (dir != 0) {
            // In from the side we move to; out towards the other side.
            final from = Offset(incoming ? .16 * dir : -.1 * dir, 0);
            return FadeTransition(
              opacity: fade,
              child: SlideTransition(position: Tween(begin: from, end: Offset.zero).animate(a), child: c),
            );
          }
          // Zooming: deeper views grow out of the old one, shallower ones settle back into place.
          final z = zoom == 0 ? 1 : zoom;
          final begin = incoming ? 1 - .07 * z : 1 + .06 * z;
          return FadeTransition(opacity: fade, child: ScaleTransition(scale: Tween(begin: begin, end: 1.0).animate(a), child: c));
        },
        child: child,
      );
}

/// Fades and lifts [child] in when first built; [index] staggers a list (capped, so long lists do not wait).
class Appear extends StatefulWidget {
  const Appear({super.key, required this.child, this.index = 0, this.dy = 14, this.dx = 0});
  final Widget child;
  final int index;
  final double dy, dx;

  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _a;
  var _started = false;

  @override
  void initState() {
    super.initState();
    const step = 38;
    final int delay = step * math.min(widget.index, 10), total = delay + Motion.base.inMilliseconds + 80;
    _c = AnimationController(vsync: this, duration: Duration(milliseconds: total));
    _a = CurvedAnimation(parent: _c, curve: Interval(delay / total, 1, curve: Motion.ease));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    Motion.off(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _a,
        child: widget.child,
        builder: (_, child) {
          final v = _a.value;
          return Opacity(
            opacity: v.clamp(0, 1),
            child: Transform.translate(offset: Offset(widget.dx * (1 - v), widget.dy * (1 - v)), child: child),
          );
        },
      );
}

/// A dot numeral that flips in like a departure board: each character drops in from [dir] (1 from below, -1 from
/// above, 0 straight fade), one after another. Built anew for every view, so it plays on each change.
class RollText extends StatefulWidget {
  const RollText(this.text, {super.key, required this.style, this.dir = 1});
  final String text;
  final TextStyle style;
  final int dir;

  @override
  State<RollText> createState() => _RollTextState();
}

class _RollTextState extends State<RollText> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Duration(milliseconds: 420 + 70 * widget.text.length));
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    Motion.off(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chars = widget.text.characters.toList(), n = chars.length, total = _c.duration!.inMilliseconds;
    final h = (widget.style.fontSize ?? 40) * .7;
    return Semantics(
      label: widget.text,
      child: ExcludeSemantics(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, ch) in chars.indexed)
            AnimatedBuilder(
              animation: _c,
              builder: (_, _) {
                final start = 70.0 * i / total, end = math.min(1.0, start + 420 / total);
                final v = Motion.spring.transform(Interval(start, end).transform(_c.value));
                final fade = Interval(start, end, curve: Curves.easeOut).transform(_c.value);
                return ClipRect(
                  child: Opacity(
                    opacity: fade,
                    child: Transform.translate(offset: Offset(0, widget.dir * h * (1 - v)), child: Text(ch, style: widget.style)),
                  ),
                );
              },
            ),
          if (n == 0) Text('', style: widget.style),
        ]),
      ),
    );
  }
}

/// Shrinks a little while pressed and springs back: buttons, tabs, day cells.
class Press extends StatefulWidget {
  const Press({super.key, required this.child, this.scale = .94});
  final Widget child;
  final double scale;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  var _down = false;
  void _set(bool v) {
    if (v != _down) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(
          scale: _down ? widget.scale : 1,
          duration: Motion.off(context) ? Duration.zero : (_down ? const Duration(milliseconds: 90) : const Duration(milliseconds: 420)),
          curve: _down ? Curves.easeOut : Motion.spring,
          child: widget.child,
        ),
      );
}

/// A red dot that breathes: a ring grows out of it and fades, every two seconds (today, the "now" line).
class Pulse extends StatefulWidget {
  const Pulse({super.key, required this.color, this.size = 8});
  final Color color;
  final double size;

  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2000));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final run = Motion.loops && !Motion.off(context);
    if (run && !_c.isAnimating) _c.repeat();
    if (!run) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(painter: _PulsePainter(_c, widget.color)),
      );
}

class _PulsePainter extends CustomPainter {
  _PulsePainter(this.a, this.color) : super(repaint: a);
  final Animation<double> a;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.shortestSide / 2;
    final v = Curves.easeOut.transform(a.value);
    if (a.value > 0) canvas.drawCircle(c, r * (1 + 1.6 * v), Paint()..color = color.withValues(alpha: .45 * (1 - v)));
    canvas.drawCircle(c, r, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PulsePainter old) => old.color != color;
}

/// Five dots lighting up in a wave, the dot-matrix way to say "loading".
class DotLoader extends StatefulWidget {
  const DotLoader({super.key, required this.color, this.dot = 4});
  final Color color;
  final double dot;

  @override
  State<DotLoader> createState() => _DotLoaderState();
}

class _DotLoaderState extends State<DotLoader> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.loops && !Motion.off(context) && !_c.isAnimating) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: MaterialLocalizations.of(context).refreshIndicatorSemanticLabel,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) => Row(mainAxisSize: MainAxisSize.min, spacing: widget.dot * .75, children: [
            for (var i = 0; i < 5; i++)
              Builder(builder: (_) {
                // A bright crest runs left to right; each dot glows as it passes.
                final phase = (_c.value * 1.4 - i * .14) % 1.0;
                final glow = _c.isAnimating ? math.max(0.0, math.sin(phase * math.pi)) : (i == 2 ? 1.0 : .35);
                return Transform.scale(
                  scale: .75 + .35 * glow,
                  child: Container(
                    width: widget.dot,
                    height: widget.dot,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color.withValues(alpha: .25 + .75 * glow)),
                  ),
                );
              }),
          ]),
        ),
      );
}

/// A bar that fills from the left once (onboarding step bars).
class FillBar extends StatelessWidget {
  const FillBar({super.key, required this.on, required this.off, this.animate = false});
  final Color on, off;
  final bool animate; // the step just reached: fills while the screen comes in

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(color: off, borderRadius: BorderRadius.circular(2)),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: animate && !Motion.off(context) ? 0 : 1, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Motion.ease,
          builder: (_, v, _) => FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: v,
            child: DecoratedBox(decoration: BoxDecoration(color: on, borderRadius: BorderRadius.circular(2))),
          ),
        ),
      );
}
