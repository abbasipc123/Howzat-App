import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';

class DockItem {
  const DockItem(this.icon, this.selectedIcon, this.label);
  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// Floating glass dock. [compact] shrinks it and hides the labels.
class GlassDock extends StatelessWidget {
  const GlassDock({super.key, required this.items, required this.index, required this.compact, required this.onTap});
  final List<DockItem> items;
  final int index;
  final bool compact;
  final ValueChanged<int> onTap;

  static const _time = Duration(milliseconds: 260);
  static const _curve = Curves.easeOutCubic;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final full = math.min(MediaQuery.sizeOf(context).width * 0.84, 360.0);
    final radius = BorderRadius.circular(40);
    final on = dark ? Colors.white : context.cs.onSurface;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        // Fixed outer height, so the page does not jump while the dock resizes.
        child: SizedBox(
          height: 60,
          child: Align(
            alignment: Alignment.center,
            child: AnimatedContainer(
              duration: _time,
              curve: _curve,
              width: compact ? full * 0.84 : full,
              height: compact ? 48 : 60,
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(dark ? 0.45 : 0.16), blurRadius: 24, offset: const Offset(0, 8))],
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: (dark ? const Color(0xFF1C1C1E) : Colors.white).withOpacity(dark ? 0.68 : 0.74),
                      borderRadius: radius,
                      border: Border.all(color: on.withOpacity(0.14)),
                    ),
                    child: Row(children: [
                      for (var i = 0; i < items.length; i++) Expanded(child: _item(i, on)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(int i, Color on) {
    final selected = i == index;
    final color = selected ? on : on.withOpacity(0.58);
    return Semantics(
      button: true,
      selected: selected,
      label: items[i].label,
      excludeSemantics: true,
      onTap: () => onTap(i),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(i),
        child: AnimatedContainer(
          duration: _time,
          curve: _curve,
          decoration: BoxDecoration(
            color: on.withOpacity(selected ? 0.13 : 0),
            borderRadius: BorderRadius.circular(32),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(selected ? items[i].selectedIcon : items[i].icon, size: 24, color: color),
            ClipRect(
              child: AnimatedAlign(
                duration: _time,
                curve: _curve,
                alignment: Alignment.topCenter,
                heightFactor: compact ? 0 : 1,
                child: AnimatedOpacity(
                  duration: _time,
                  opacity: compact ? 0 : 1,
                  child: Text(
                    items[i].label,
                    maxLines: 1,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(fontSize: 11, height: 1.2, color: color, fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
