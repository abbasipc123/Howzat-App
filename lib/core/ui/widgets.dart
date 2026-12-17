import 'dart:io';
import 'dart:ui' show FontFeature, ImageFilter;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';

/// Gradient canvas behind every screen (same olive-tinted near-black as the old app).
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final hz = context.hz;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.35, 1],
          colors: [hz.gradientTop, Theme.of(context).canvasColor, hz.gradientBottom],
        ),
      ),
      child: child,
    );
  }
}

/// Frosted-glass surface — same look as the "Ready to score a match?" panel on Home.
class GlassSurface extends StatelessWidget {
  const GlassSurface({super.key, required this.child, this.radius = 20});
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final on = dark ? Colors.white : context.cs.onSurface;
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(dark ? 0.35 : 0.10), blurRadius: 24, spreadRadius: -4, offset: const Offset(0, 8))],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: (dark ? const Color(0xFF1C1C1E) : Colors.white).withOpacity(dark ? 0.68 : 0.74),
              borderRadius: r,
              border: Border.all(color: on.withOpacity(0.14)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// A tappable list entry on a [GlassSurface]. Drop-in replacement for [AppCard].
class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.onLongPress, this.radius = 20});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double radius;

  @override
  Widget build(BuildContext context) => GlassSurface(
        radius: radius,
        child: AppCard(
          radius: radius,
          padding: padding,
          onTap: onTap,
          onLongPress: onLongPress,
          color: Colors.transparent,
          borderColor: Colors.transparent,
          child: child,
        ),
      );
}

/// Soft card with hairline border. Tappable when [onTap] is set.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.onLongPress,
    this.color,
    this.borderColor,
    this.radius = 20,
    this.gradient,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final r = BorderRadius.circular(radius);
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          color: gradient == null ? (color ?? cs.surfaceContainerLow) : null,
          gradient: gradient,
          borderRadius: r,
          border: Border.all(color: borderColor ?? cs.outlineVariant),
        ),
        child: InkWell(
          borderRadius: r,
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          onLongPress: onLongPress,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Primary call-to-action: accent gradient, soft glow, pressed-scale.
class PrimaryButton extends StatefulWidget {
  const PrimaryButton({super.key, required this.label, required this.onPressed, this.icon, this.expand = true, this.height = 54});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;
  final double height;
  @override
  State<PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<PrimaryButton> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final enabled = widget.onPressed != null;
    final hsl = HSLColor.fromColor(cs.primary);
    final lighter = hsl.withLightness((hsl.lightness + 0.08).clamp(0, 1)).toColor();
    final child = AnimatedScale(
      scale: _down ? 0.97 : 1,
      duration: const Duration(milliseconds: 90),
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Container(
          height: widget.height,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [lighter, cs.primary]),
            borderRadius: BorderRadius.circular(16),
            boxShadow: enabled ? [BoxShadow(color: cs.primary.withOpacity(0.28), blurRadius: 18, offset: const Offset(0, 6))] : null,
          ),
          child: Row(
            mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.icon != null) ...[Icon(widget.icon, size: 20, color: cs.onPrimary), const SizedBox(width: 8)],
              Text(widget.label, style: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.w800, fontSize: 16, letterSpacing: 0.2)),
            ],
          ),
        ),
      ),
    );
    return GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: enabled
          ? () {
              HapticFeedback.lightImpact();
              widget.onPressed!();
            }
          : null,
      child: child,
    );
  }
}

class GhostButton extends StatelessWidget {
  const GhostButton({super.key, required this.label, required this.onPressed, this.icon, this.danger = false});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool danger;
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final c = danger ? cs.error : cs.onSurface;
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: icon == null ? const SizedBox.shrink() : Icon(icon, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: c,
        minimumSize: const Size(0, 48),
        side: BorderSide(color: danger ? cs.error.withOpacity(0.5) : cs.outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
      child: Row(
        children: [
          Expanded(child: Text(title, style: context.tt.titleMedium)),
          if (action != null)
            GestureDetector(
              onTap: onAction,
              child: Text(action!, style: context.tt.labelLarge?.copyWith(color: context.cs.primary)),
            ),
        ],
      ),
    );
  }
}

/// Small rounded label.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color, this.filled = false, this.icon, this.dot = false});
  final String text;
  final Color? color;
  final bool filled;
  final IconData? icon;
  final bool dot;
  @override
  Widget build(BuildContext context) {
    final c = color ?? context.cs.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: filled ? c : c.withOpacity(0.14),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (dot) ...[Container(width: 6, height: 6, decoration: BoxDecoration(color: filled ? context.cs.onPrimary : c, shape: BoxShape.circle)), const SizedBox(width: 6)],
        if (icon != null) ...[Icon(icon, size: 13, color: filled ? context.cs.onPrimary : c), const SizedBox(width: 4)],
        Text(text,
            style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.5, color: filled ? context.cs.onPrimary : c)),
      ]),
    );
  }
}

/// Round avatar with team logo (if a PNG exists) or coloured initials.
class TeamAvatar extends StatelessWidget {
  const TeamAvatar({super.key, required this.name, this.logo, this.size = 44});
  final String name;
  final File? logo;
  final double size;

  static const _hues = [95.0, 160.0, 200.0, 25.0, 280.0, 340.0, 45.0, 180.0];
  @override
  Widget build(BuildContext context) {
    final hue = _hues[name.codeUnits.fold<int>(0, (a, b) => a + b) % _hues.length];
    final base = HSLColor.fromAHSL(1, hue, 0.55, context.isDark ? 0.42 : 0.5).toColor();
    final initials = name.trim().isEmpty
        ? '?'
        : name.trim().split(RegExp(r'\s+')).take(2).map((w) => w[0]).join().toUpperCase();
    final hasLogo = logo != null && logo!.existsSync();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: hasLogo ? null : LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [base.withOpacity(0.95), base.withOpacity(0.6)]),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        image: hasLogo ? DecorationImage(image: FileImage(logo!), fit: BoxFit.cover) : null,
      ),
      alignment: Alignment.center,
      child: hasLogo ? null : Text(initials, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.36)),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: context.cs.primary.withOpacity(0.12), shape: BoxShape.circle),
            child: Icon(icon, size: 32, color: context.cs.primary),
          ),
          const SizedBox(height: 16),
          Text(title, style: context.tt.titleMedium, textAlign: TextAlign.center),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(message!, style: context.tt.bodySmall, textAlign: TextAlign.center),
          ],
          if (action != null) ...[const SizedBox(height: 18), action!],
        ]),
      ),
    );
  }
}

/// Label + big value, used in score summaries.
class Stat extends StatelessWidget {
  const Stat(this.label, this.value, {super.key, this.big = false, this.align = CrossAxisAlignment.start});
  final String label;
  final String value;
  final bool big;
  final CrossAxisAlignment align;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: align, mainAxisSize: MainAxisSize.min, children: [
        Text(label.toUpperCase(), style: context.tt.labelSmall),
        const SizedBox(height: 2),
        Text(value, style: (big ? context.tt.headlineSmall : context.tt.titleMedium)?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
      ]);
}

void showToast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> confirm(BuildContext context, {required String title, String? message, String ok = 'Confirm', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(c, true),
          child: Text(ok, style: TextStyle(color: danger ? c.cs.error : c.cs.primary, fontWeight: FontWeight.w800)),
        ),
      ],
    ),
  );
  return r ?? false;
}

Future<String?> promptText(BuildContext context, {required String title, String hint = '', String initial = '', String ok = 'Add'}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctrl, autofocus: true, textCapitalization: TextCapitalization.words, decoration: InputDecoration(hintText: hint), onSubmitted: (v) => Navigator.pop(c, v)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, null), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(c, ctrl.text), child: Text(ok, style: TextStyle(color: c.cs.primary, fontWeight: FontWeight.w800))),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------------------
// Original-app building blocks (HairlineDivider, AccentBadge, TableCard)
// ---------------------------------------------------------------------------------------

/// A one-pixel line in the outline colour, used between rows of a table card.
class HairlineDivider extends StatelessWidget {
  const HairlineDivider({super.key});
  @override
  Widget build(BuildContext context) => Container(height: 1, width: double.infinity, color: context.cs.outline.withOpacity(0.5));
}

/// Small upper-case tag in a tinted box, such as FINAL RESULT, LIVE or FREE HIT.
class AccentBadge extends StatelessWidget {
  const AccentBadge(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = color ?? context.cs.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: c.withOpacity(0.12), borderRadius: BorderRadius.circular(7), border: Border.all(color: c.withOpacity(0.25))),
      child: Text(text.toUpperCase(), style: context.tt.labelSmall?.copyWith(fontWeight: FontWeight.w700, color: c)),
    );
  }
}

/// A card that holds a table: a title bar on top, rows separated by hairlines.
class TableCard extends StatelessWidget {
  const TableCard({super.key, required this.title, this.trailing, required this.children});
  final String title;
  final String? trailing;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final light = !context.isDark;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
      // The outline is painted on top, so the header cannot cover its rounded corners.
      foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: cs.outline)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: light ? const Color(0xFF3A3D42) : cs.surface,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Flexible(child: Text(title, style: context.tt.titleSmall?.copyWith(color: light ? Colors.white : cs.primary))),
            if (trailing != null && trailing!.isNotEmpty) Text(trailing!, style: context.tt.labelMedium?.copyWith(color: light ? Colors.white : cs.onSurfaceVariant)),
          ]),
        ),
        ...children,
      ]),
    );
  }
}


/// Partnership split bar, styled like the head-to-head bar: two rounded segments (batter A in the
/// primary colour, batter B in the success colour) sized by the runs each scored, with the
/// batters' names and figures underneath.
class PartnershipBar extends StatelessWidget {
  const PartnershipBar({
    super.key,
    required this.label,
    required this.runs,
    required this.balls,
    required this.nameA,
    required this.runsA,
    required this.ballsA,
    required this.nameB,
    required this.runsB,
    required this.ballsB,
  });
  final String label, nameA, nameB;
  final int runs, balls, runsA, ballsA, runsB, ballsB;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final tt = context.tt;
    final colorB = context.hz.success;
    final a = runsA < 0 ? 0 : runsA;
    final b = runsB < 0 ? 0 : runsB;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label, style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
        Text('$runs ($balls)', style: tt.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
      ]),
      const SizedBox(height: 8),
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 10,
          child: Row(children: [
            if (a + b == 0)
              Expanded(child: Container(color: cs.surfaceContainerHigh))
            else ...[
              if (a > 0) Expanded(flex: a, child: Container(color: cs.primary)),
              if (a > 0 && b > 0) const SizedBox(width: 3),
              if (b > 0) Expanded(flex: b, child: Container(color: colorB)),
            ],
          ]),
        ),
      ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: Text('$nameA  $runsA($ballsA)', maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.labelMedium?.copyWith(color: cs.primary))),
        const SizedBox(width: 8),
        Expanded(child: Text('$nameB  $runsB($ballsB)', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end, style: tt.labelMedium?.copyWith(color: colorB))),
      ]),
    ]);
  }
}
