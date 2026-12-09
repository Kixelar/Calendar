import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'google.dart';
import 'l10n/app_localizations.dart';
import 'motion.dart';
import 'screens/event.dart';
import 'store.dart';
import 'theme.dart';
import 'view.dart';

/// Shared building blocks matching the mockup's CSS classes (.lbl, .row, .sec, .btn, .sw, .mk, .hero...).

AppLocalizations l10n(BuildContext c) => AppLocalizations.of(c)!;
String loc(BuildContext c) => Localizations.localeOf(c).toString();
// 12-hour times always use "AM/PM": the Polish locale data abbreviates them to "a"/"p".
String hm(BuildContext c, DateTime t) => Look.use24h ? DateFormat.Hm(loc(c)).format(t) : DateFormat('h:mm a', 'en').format(t);

/// The clock part only ("14:00" or "2:00"), for narrow places; [ampm] gives the "PM" that goes under or beside it.
String hmShort(BuildContext c, DateTime t) => (Look.use24h ? DateFormat.Hm(loc(c)) : DateFormat('h:mm', loc(c))).format(t);
String ampm(BuildContext c, DateTime t) => Look.use24h ? '' : DateFormat('a', 'en').format(t);

/// Time for the 48px column of event rows: in 12-hour format "AM/PM" goes on a second small line so it fits.
Widget timeCell(BuildContext c, DateTime t, Color color) => Look.use24h
    ? Text(hmShort(c, t), softWrap: false, overflow: TextOverflow.visible, style: T.labelMd(color))
    : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(hmShort(c, t), softWrap: false, overflow: TextOverflow.visible, style: T.labelMd(color)),
        Text(ampm(c, t), style: T.labelSm(color)),
      ]);

/// Lettera Mono's capitals sit 0.1 em above the middle of its line box (ascent 750, descent 250, cap 703):
/// moves [child] down so the letters look centred in a circle or on a line.
Widget monoCentred(Widget child, double fontSize) => Transform.translate(offset: Offset(0, fontSize * 0.1), child: child);

/// Uppercase small mono label (.lbl).
class Lbl extends StatelessWidget {
  const Lbl(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) =>
      Text(text.toUpperCase(), style: T.labelSm(color ?? Tok.of(context).secondary), overflow: TextOverflow.ellipsis);
}

/// Calendar marker (.mk and its variants).
class Marker extends StatelessWidget {
  const Marker(this.shape, {super.key, this.color});
  final Shape shape;
  final Color? color; // defaults to the display colour; inverted inside a pressed chip
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(10, 10), painter: _MarkerPainter(shape, color ?? Tok.of(context).display));
}

class _MarkerPainter extends CustomPainter {
  _MarkerPainter(this.shape, this.color);
  final Shape shape;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final c = size.center(Offset.zero);
    switch (shape) {
      case Shape.dot:
        canvas.drawCircle(c, 5, fill);
      case Shape.square:
        canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(2)), fill);
      case Shape.half:
        canvas.drawCircle(c, 4.25, line);
        canvas.drawArc(Rect.fromCircle(center: c, radius: 4.25), 1.5708, 3.1416, true, fill);
      case Shape.diamond:
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(0.7854);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 8, height: 8), const Radius.circular(1)), fill);
        canvas.restore();
      case Shape.ring:
        canvas.drawCircle(c, 4.25, line);
      case Shape.dash:
        for (var i = 0; i < 8; i++) {
          canvas.drawArc(Rect.fromCircle(center: c, radius: 4.25), i * 0.7854, 0.45, false, line);
        }
      case Shape.triangle:
        canvas.drawPath(_poly([5, 0.6, 9.8, 9.2, 0.2, 9.2]), fill);
      case Shape.triangleDown:
        canvas.drawPath(_poly([5, 9.4, 9.8, 0.8, 0.2, 0.8]), fill);
      case Shape.openSquare:
        canvas.drawRRect(_box, line);
      case Shape.openDiamond:
        canvas.drawPath(_poly([5, 0.8, 9.2, 5, 5, 9.2, 0.8, 5]), line..strokeJoin = StrokeJoin.round);
      case Shape.plus:
        _cross(canvas, c, 0, fill);
      case Shape.cross:
        _cross(canvas, c, 0.7854, fill);
      case Shape.star:
        canvas.drawPath(_poly([5, 0.3, 6.3, 3.6, 9.8, 3.8, 7.1, 6, 8, 9.5, 5, 7.6, 2, 9.5, 2.9, 6, 0.2, 3.8, 3.7, 3.6]), fill);
      case Shape.hexagon:
        canvas.drawPath(_poly([5, 0.2, 9.2, 2.6, 9.2, 7.4, 5, 9.8, 0.8, 7.4, 0.8, 2.6]), fill);
      case Shape.heart:
        canvas.drawPath(
            Path()
              ..moveTo(5, 9.3)
              ..cubicTo(2.8, 7.6, 0.3, 5.8, 0.3, 3.4)
              ..cubicTo(0.3, 1.8, 1.5, 0.7, 2.9, 0.7)
              ..cubicTo(3.9, 0.7, 4.6, 1.3, 5, 2)
              ..cubicTo(5.4, 1.3, 6.1, 0.7, 7.1, 0.7)
              ..cubicTo(8.5, 0.7, 9.7, 1.8, 9.7, 3.4)
              ..cubicTo(9.7, 5.8, 7.2, 7.6, 5, 9.3)
              ..close(),
            fill);
      case Shape.target:
        canvas.drawCircle(c, 4.25, line);
        canvas.drawCircle(c, 1.7, fill);
      case Shape.squareDot:
        canvas.drawRRect(_box, line);
        canvas.drawCircle(c, 1.7, fill);
      case Shape.slice:
        canvas.drawPath(
            Path()
              ..moveTo(5, 5)
              ..lineTo(5, 0)
              ..arcTo(Rect.fromCircle(center: c, radius: 5), -1.5708, -4.7124, false)
              ..close(),
            fill);
      case Shape.diagonal:
        canvas.drawRRect(_box, line);
        canvas.drawPath(_poly([1, 2.5, 1, 9, 7.5, 9]), fill);
      case Shape.bar:
        canvas.drawRRect(RRect.fromLTRBR(0, 3, 10, 7, const Radius.circular(2)), fill);
      case Shape.pillar:
        canvas.drawRRect(RRect.fromLTRBR(3, 0, 7, 10, const Radius.circular(2)), fill);
      case Shape.twoDots:
        canvas.drawCircle(const Offset(2.4, 5), 2.3, fill);
        canvas.drawCircle(const Offset(7.6, 5), 2.3, fill);
      case Shape.openTriangle:
        canvas.drawPath(_poly([5, 1.6, 9, 8.6, 1, 8.6]), line..strokeJoin = StrokeJoin.round);
      case Shape.topHalf:
        canvas.drawRRect(_box, line);
        canvas.drawRRect(RRect.fromLTRBAndCorners(1, 1, 9, 5, topLeft: const Radius.circular(1.3), topRight: const Radius.circular(1.3)), fill);
    }
  }

  static final _box = RRect.fromLTRBR(0.75, 0.75, 9.25, 9.25, const Radius.circular(1.5));

  /// Closed polygon from x, y pairs in the 10×10 marker box.
  static Path _poly(List<double> p) {
    final path = Path()..moveTo(p[0], p[1]);
    for (var i = 2; i < p.length; i += 2) {
      path.lineTo(p[i], p[i + 1]);
    }
    return path..close();
  }

  static void _cross(Canvas canvas, Offset c, double angle, Paint fill) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(angle);
    final long = angle == 0 ? 5.0 : 5.6;
    canvas.drawRRect(RRect.fromLTRBR(-1.5, -long, 1.5, long, const Radius.circular(0.6)), fill);
    canvas.drawRRect(RRect.fromLTRBR(-long, -1.5, long, 1.5, const Radius.circular(0.6)), fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MarkerPainter old) => old.shape != shape || old.color != color;
}

/// List row with a bottom hairline (.row).
class RowItem extends StatelessWidget {
  const RowItem({super.key, required this.children, this.onTap, this.border = true});
  final List<Widget> children;
  final VoidCallback? onTap;
  final bool border;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          decoration: BoxDecoration(
              border: border ? Border(bottom: BorderSide(color: Tok.of(context).borderSubtle)) : null),
          child: Row(spacing: 16, children: children),
        ),
      );
}

/// Section with header row (.sec + .sec-h).
class Section extends StatelessWidget {
  const Section({super.key, required this.left, this.right, this.trailing, required this.children, this.leftColor});
  final String left;
  final String? right;
  final Widget? trailing;
  final Color? leftColor;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 32),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Tok.of(context).borderSubtle))),
            child: Row(children: [
              Expanded(child: Lbl(left, color: leftColor)),
              if (right != null) Lbl(right!),
              ?trailing,
            ]),
          ),
          ...children,
        ]),
      );
}

/// Pill switch (.sw).
class Toggle extends StatelessWidget {
  const Toggle({super.key, required this.value, required this.onChanged, required this.label});
  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;
  @override
  Widget build(BuildContext context) {
    final t = Tok.of(context);
    return Semantics(
      toggled: value,
      label: label,
      child: GestureDetector(
        onTap: () => onChanged(!value),
        child: Press(
          scale: .92,
          child: AnimatedContainer(
          duration: Motion.off(context) ? Duration.zero : const Duration(milliseconds: 260),
          curve: const Cubic(0.2, 0, 0, 1),
          width: 48,
          height: 28,
          padding: const EdgeInsets.all(3),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          decoration: BoxDecoration(
            color: value ? t.display : null,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: value ? t.display : t.borderControl),
          ),
          // The knob stretches while it travels, like a drop of ink.
          child: TweenAnimationBuilder<double>(
            key: ValueKey(value),
            tween: Tween(begin: Motion.off(context) ? 1 : 0, end: 1),
            duration: const Duration(milliseconds: 300),
            builder: (_, v, _) => AnimatedContainer(
              duration: Motion.off(context) ? Duration.zero : const Duration(milliseconds: 260),
              width: 20 + 6 * math.sin(v * math.pi),
              height: 20,
              decoration: BoxDecoration(color: value ? t.bg : t.secondary, borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ),
        ),
      ),
    );
  }
}

/// Pill button styles: .btn-p primary, .btn-s outlined, .btn-d destructive red, .btn-t text only.
enum BtnKind { primary, secondary, danger, text }

/// Pill button (.btn).
class Btn extends StatelessWidget {
  const Btn(this.text, {super.key, required this.onTap, this.kind = BtnKind.primary, this.busy = false, this.icon});
  final String text;
  final VoidCallback? onTap;
  final BtnKind kind;
  final bool busy;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final t = Tok.of(context);
    final (bg, fg) = switch (kind) {
      BtnKind.primary => (t.display, t.bg),
      BtnKind.secondary => (Colors.transparent, t.display),
      BtnKind.danger => (t.accent, Colors.white),
      BtnKind.text => (Colors.transparent, t.primary),
    };
    return Press(
      scale: .96,
      child: Material(
      color: bg,
      shape: StadiumBorder(side: kind == BtnKind.secondary ? BorderSide(color: t.borderControl) : BorderSide.none),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: busy ? null : onTap,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          alignment: Alignment.center,
          child: AnimatedSwitcher(
            duration: Motion.off(context) ? Duration.zero : Motion.fast,
            child: busy
                ? DotLoader(key: const ValueKey('busy'), color: fg)
                : Row(key: const ValueKey('label'), mainAxisSize: MainAxisSize.min, spacing: 8, children: [
                    if (icon != null) Icon(icon, size: 20, color: fg),
                    // Shrinks a label that is a few pixels too wide (Lettera Mono is broad) instead of cutting it.
                    Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(text.toUpperCase(), style: T.labelMd(fg), maxLines: 1))),
                  ]),
          ),
        ),
      ),
      ),
    );
  }
}

/// 44px round icon button (.ib).
class IconBtn extends StatelessWidget {
  const IconBtn(this.icon, {super.key, required this.onTap, required this.label});
  final IconData icon;
  final VoidCallback? onTap;
  final String label;
  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onTap,
        tooltip: label,
        icon: Icon(icon, size: 24, color: Tok.of(context).primary),
        padding: EdgeInsets.zero,
        // Material 3 pads icon buttons to 48px; the mockup's .ib is 44px.
        style: IconButton.styleFrom(minimumSize: const Size(44, 44), fixedSize: const Size(44, 44), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      );
}

/// "Back" link at the top of sub screens (.back).
class BackBar extends StatelessWidget {
  const BackBar({super.key, this.label, this.actions = const []});
  final String? label; // defaults to "Back"
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
        child: SizedBox(
          height: 44,
          child: Row(children: [
            InkWell(
              onTap: () => Navigator.pop(context),
              child: Row(mainAxisSize: MainAxisSize.min, spacing: 2, children: [
                Icon(Icons.chevron_left, size: 20, color: Tok.of(context).secondary),
                Lbl(label ?? l10n(context).back),
              ]),
            ),
            const Spacer(),
            ...actions,
          ]),
        ),
      );
}

/// Block of rows with a top hairline, 32px below the previous block (.grp).
class Group extends StatelessWidget {
  const Group({super.key, required this.children, this.gap = 32});
  final List<Widget> children;
  final double gap; // 0 inside dialogs, where the parent already spaces its blocks
  @override
  Widget build(BuildContext context) => Container(
        margin: EdgeInsets.only(top: gap),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: Tok.of(context).borderSubtle))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

/// Settings-style row: label on the left, value and optional chevron on the right.
class ValueRow extends StatelessWidget {
  const ValueRow(this.label, {super.key, this.value, this.valueColor, this.trailing, this.onTap, this.scroll = false});
  final String label;
  final String? value;
  final Color? valueColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool scroll; // a long value runs like a ticker (event details) instead of ending in dots
  @override
  Widget build(BuildContext context) => RowItem(onTap: onTap, children: [
        Expanded(child: Text(label)),
        if (value != null)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 170),
            child: scroll
                ? Marquee(value!.toUpperCase(), style: T.labelSm(valueColor ?? Tok.of(context).secondary))
                : Lbl(value!, color: valueColor),
          ),
        ?trailing,
        if (onTap != null) Icon(Icons.chevron_right, size: 20, color: Tok.of(context).secondary),
      ]);
}

/// Big number + title and caption with prev/next arrows (.title).
/// Without a title the caption takes the title's look on the lower line (year view).
class Hero2 extends StatelessWidget {
  const Hero2({super.key, required this.big, this.title, required this.caption, required this.onMove, this.roll = 1});
  final String big, caption;
  final String? title;
  final ValueChanged<int> onMove;
  final int roll; // the big number flips in from below (1, next), above (-1, previous) or fades in (0)
  @override
  Widget build(BuildContext context) {
    final t = Tok.of(context);
    final head = T.labelSm(t.display).copyWith(fontSize: 12, height: 18 / 12, letterSpacing: 1.2);
    final sub = T.labelSm(t.secondary).copyWith(height: 16 / 11);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 10, 14),
      child: Row(children: [
        // No min-width (mockup has 68px): the gap to the text stays the same for "1", "44" and "2026" (owner).
        RollText(big, dir: roll, style: T.displayLg(t.display).copyWith(fontSize: 44, height: 1, letterSpacing: .9)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (title == null) SizedBox(height: head.fontSize! * head.height!),
            Appear(
              dx: 18 * roll.toDouble(),
              dy: 0,
              child: Semantics(
                header: true,
                child: Text((title ?? caption).toUpperCase(), style: head, maxLines: 1, softWrap: false, overflow: TextOverflow.fade),
              ),
            ),
            if (title != null)
              Appear(index: 2, dx: 18 * roll.toDouble(), dy: 0, child: Text(caption.toUpperCase(), style: sub, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
        ),
        IconBtn(Icons.chevron_left, onTap: () => onMove(-1), label: l10n(context).previous),
        IconBtn(Icons.chevron_right, onTap: () => onMove(1), label: l10n(context).following),
      ]),
    );
  }
}

/// One event line: time, marker, title, location or "in N min" (.row in day/month lists).
class EventRow extends StatelessWidget {
  const EventRow(this.e, this.store, {super.key, this.now, this.border = true, this.red = true});
  final Ev e;
  final Store store;
  final DateTime? now;
  final bool border;
  final bool red; // the mockup allows one red mark per screen; the day view spends it on the now line
  @override
  Widget build(BuildContext context) {
    final t = Tok.of(context);
    final n = now ?? DateTime.now();
    final past = Look.dimPast && !e.allDay && !e.end.isAfter(n);
    final soon = (e.start.difference(n).inSeconds + 59) ~/ 60;
    final cal = store.cal(e.calId);
    return RowItem(border: border, onTap: () => openEvent(context, e, store), children: [
      SizedBox(
        width: 48,
        // Like the mockup's span, the time never wraps; it may run a hair past the 48px column.
        child: e.allDay
            ? Center(
                child: Icon(Icons.wb_sunny_outlined, size: 18, color: t.secondary, semanticLabel: l10n(context).allDay),
              )
            : Align(alignment: Alignment.centerLeft, child: timeCell(context, e.start, past ? t.secondary : t.display)),
      ),
      Marker(cal?.shape ?? Shape.dot),
      Expanded(
        child: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(past ? t.secondary : t.primary)),
      ),
      if (!e.allDay && e.start.isAfter(n) && soon <= 60)
        Lbl(l10n(context).inMin(soon), color: red ? t.accentText : t.primary)
      else if ((cal?.holiday ?? false ? l10n(context).holiday : e.location ?? cal?.name) case final s? when s.isNotEmpty)
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 110), child: Lbl(s)),
    ]);
  }
}

/// One-line text that, when too long, scrolls to its end, pauses, jumps back and repeats.
/// Plain ellipsis when the system asks to reduce motion.
class Marquee extends StatefulWidget {
  const Marquee(this.text, {super.key, required this.style});
  final String text;
  final TextStyle style;
  @override
  State<Marquee> createState() => _MarqueeState();
}

/// Text too long for its space waits at its start, runs left followed by a copy until the copy sits where the text
/// began, and waits again, like a news ticker (owner, 2026-11-15). Text that fits stands still.
class _MarqueeState extends State<Marquee> with SingleTickerProviderStateMixin {
  static const _pause = 1.5, _speed = 30.0, _gap = 32.0; // seconds at the start, pixels per second, pixels between copies
  late final _c = AnimationController(vsync: this);
  double _over = 0;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  // Started after the frame: changing the controller during build would rebuild listeners mid-build.
  void _run(double over) {
    if (over == _over) return;
    _over = over;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (over <= 0) {
        _c.stop();
        return;
      }
      _c.duration = Duration(milliseconds: ((_pause + over / _speed) * 1000).round());
      _c.repeat();
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final tp = TextPainter(
          text: TextSpan(text: widget.text, style: widget.style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final fits = tp.width <= box.maxWidth;
        final still = fits || MediaQuery.disableAnimationsOf(context);
        final run = tp.width + _gap; // one full turn: the copy reaches the start
        _run(still ? 0 : run);
        if (still) return Text(widget.text, style: widget.style, maxLines: 1, overflow: TextOverflow.ellipsis);
        final scroll = run / _speed, total = _pause + scroll;
        return SizedBox(
          width: box.maxWidth,
          height: tp.height,
          child: ClipRect(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, child) {
                final s = (_c.value * total - _pause).clamp(0, scroll);
                return Transform.translate(offset: Offset(-run * s / scroll, 0), child: child);
              },
              child: OverflowBox(
                maxWidth: double.infinity,
                alignment: Alignment.centerLeft,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(widget.text, style: widget.style, maxLines: 1, softWrap: false),
                  const SizedBox(width: _gap),
                  Text(widget.text, style: widget.style, maxLines: 1, softWrap: false),
                ]),
              ),
            ),
          ),
        );
      });
}

void openEvent(BuildContext c, Ev e, Store store) =>
    Navigator.push(c, MaterialPageRoute(builder: (_) => EventDetails(e, store)));

/// Splits a day's events into all-day and timed lists.
(List<Ev>, List<Ev>) splitAllDay(List<Ev> evs) =>
    (evs.where((e) => e.allDay).toList(), evs.where((e) => !e.allDay).toList());

/// Filter chip (.chip): pill with optional leading widget, filled when pressed.
class Chip2 extends StatelessWidget {
  const Chip2(this.label, {super.key, this.pressed = false, required this.onTap, this.leading});
  final String label;
  final bool pressed;
  final VoidCallback onTap;
  final Widget? leading;
  @override
  Widget build(BuildContext context) {
    final t = Tok.of(context);
    return Semantics(
      button: true,
      selected: pressed,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: ShapeDecoration(
            color: pressed ? t.display : null,
            shape: StadiumBorder(side: BorderSide(color: pressed ? t.display : t.borderControl)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
            ?leading,
            Text(label.toUpperCase(), style: T.labelSm(pressed ? t.bg : t.primary)),
          ]),
        ),
      ),
    );
  }
}

/// Person initials in a circle (.av); [filled] for people already chosen (.av-f), [dashed] for "invite more".
class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.filled = false, this.icon});
  final String name;
  final bool filled;
  final IconData? icon; // shown instead of initials
  @override
  Widget build(BuildContext context) {
    final t = Tok.of(context);
    final words = name.split(RegExp(r'[\s@.]+')).where((w) => w.isNotEmpty).take(2);
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: filled ? t.display : null, border: Border.all(color: filled ? t.display : t.borderControl)),
      child: icon != null
          ? Icon(icon, size: 18, color: t.display)
          : monoCentred(Text(words.map((w) => w[0]).join().toUpperCase(), style: T.labelSm(filled ? t.bg : t.display)), 11),
    );
  }
}

/// Full-screen single choice list (repeat, reminder, calendar). Pops `(value,)` so a null value differs from "back".
class Pick<V> extends StatelessWidget {
  const Pick({super.key, required this.title, required this.options, required this.selected, this.leading});
  final String title;
  final List<(V, String)> options;
  final V selected;
  final Widget Function(V)? leading;
  @override
  Widget build(BuildContext context) {
    final t = Tok.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const BackBar(),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(24, 24, 24, 24), children: [
              Text(title, style: T.headlineLg(t.display)),
              Group(children: [
                for (final (v, label) in options)
                  RowItem(onTap: () => Navigator.pop(context, (v,)), children: [
                    ?leading?.call(v),
                    Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    if (v == selected) Icon(Icons.check, size: 20, color: t.display),
                  ]),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

Future<(V,)?> pick<V>(BuildContext c, Pick<V> page) => Navigator.push<(V,)>(c, MaterialPageRoute(builder: (_) => page));

/// Yes/no dialog for a destructive [action] (red button).
Future<bool> confirm(BuildContext context, String title, String body, String action) async =>
    await showDialog<bool>(
      context: context,
      barrierColor: const Color(0xA3000000),
      builder: (c) {
        final t = Tok.of(c), l = l10n(c);
        return Dialog(
          backgroundColor: t.surfaceRaised,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: t.borderSubtle)),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
              Text(title, style: T.headlineMd(t.display)),
              Text(body, style: T.bodySm(t.secondary)),
              Row(spacing: 8, children: [
                Expanded(child: Btn(l.cancel, kind: BtnKind.secondary, onTap: () => Navigator.pop(c, false))),
                Expanded(child: Btn(action, kind: BtnKind.danger, onTap: () => Navigator.pop(c, true))),
              ]),
            ]),
          ),
        );
      },
    ) ??
    false;

/// Segmented choice (.seg).
Widget seg<V>(BuildContext c, List<(V, String)> options, V value, ValueChanged<V> onChanged) {
  final t = Tok.of(c);
  return Container(
    height: 40,
    margin: const EdgeInsets.only(top: 16),
    padding: const EdgeInsets.all(3),
    decoration: ShapeDecoration(shape: StadiumBorder(side: BorderSide(color: t.borderControl))),
    child: Row(children: [
      for (final (v, label) in options)
        Expanded(
          child: Semantics(
            button: true,
            selected: v == value,
            child: InkWell(
              onTap: () => onChanged(v),
              customBorder: const StadiumBorder(),
              child: Container(
                alignment: Alignment.center,
                decoration: ShapeDecoration(color: v == value ? t.display : null, shape: const StadiumBorder()),
                child: Text(label.toUpperCase(), style: T.labelSm(v == value ? t.bg : t.secondary)),
              ),
            ),
          ),
        ),
    ]),
  );
}
