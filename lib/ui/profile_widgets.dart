import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';

String fmtNum(double? v, [int digits = 1]) => v == null ? '—' : v.toStringAsFixed(digits);
String pctText(double? v) => v == null ? '—' : '${v.round()}%';
String shortDate(int ms) => DateFormat('d MMM yyyy').format(DateTime.fromMillisecondsSinceEpoch(ms));
String shortDay(int ms) => DateFormat('d MMM').format(DateTime.fromMillisecondsSinceEpoch(ms));

final Map<String, Uint8List?> _decoded = {};

/// Image from base64, decoded once so it does not flicker on rebuild.
ImageProvider? base64Image(String? data) {
  if (data == null || data.isEmpty) return null;
  if (_decoded.length > 200) _decoded.clear();
  final bytes = _decoded.putIfAbsent(data, () {
    try {
      return base64Decode(data.replaceAll(RegExp(r'\s'), ''));
    } catch (_) {
      return null;
    }
  });
  return bytes == null ? null : MemoryImage(bytes);
}

/// Picture if there is one, otherwise initials.
class Avatar64 extends StatelessWidget {
  const Avatar64({super.key, required this.name, this.data, this.size = 48});
  final String name;
  final String? data;
  final double size;
  @override
  Widget build(BuildContext context) {
    final img = base64Image(data);
    final fallback = TeamAvatar(name: name, size: size);
    if (img == null) return fallback;
    return ClipOval(child: Image(image: img, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback));
  }
}

class StatItem {
  const StatItem(this.label, this.value, [this.note]);
  final String label, value;
  final String? note;
}

/// Tiles grow with their text, so they never clip on small screens or large fonts.
class StatGrid extends StatelessWidget {
  const StatGrid(this.items, {super.key, this.columns = 3});
  final List<StatItem> items;
  final int columns;
  @override
  Widget build(BuildContext context) {
    return Column(children: [
      for (var row = 0; row < items.length; row += columns)
        Padding(
          padding: EdgeInsets.only(top: row == 0 ? 0 : 10),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = row; i < row + columns; i++) ...[
                if (i > row) const SizedBox(width: 10),
                Expanded(child: i < items.length ? _tile(context, items[i]) : const SizedBox()),
              ],
            ]),
          ),
        ),
    ]);
  }

  Widget _tile(BuildContext context, StatItem s) => AppCard(
        padding: const EdgeInsets.all(12),
        radius: 16,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.label.toUpperCase(), style: context.tt.labelSmall, maxLines: 2),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(s.value, style: context.tt.headlineSmall)),
          if (s.note != null) Text(s.note!, style: context.tt.bodySmall?.copyWith(fontSize: 11), maxLines: 2),
        ]),
      );
}

/// A screen with a header and swipeable chip tabs, all in one scroll view.
class TabbedPage extends StatefulWidget {
  const TabbedPage({super.key, required this.appBar, required this.tabs, required this.builder, this.header = const []});
  final PreferredSizeWidget appBar;
  final List<Widget> header;
  final List<String> tabs;
  final List<Widget> Function(BuildContext context, int tab, void Function(int) go) builder;
  @override
  State<TabbedPage> createState() => _TabbedPageState();
}

class _TabbedPageState extends State<TabbedPage> {
  int _tab = 0;
  late final _keys = List.generate(widget.tabs.length, (_) => GlobalKey());
  final _chips = ScrollController();

  @override
  void dispose() {
    _chips.dispose();
    super.dispose();
  }

  void _go(int i) {
    if (i < 0 || i >= widget.tabs.length || i == _tab) return;
    setState(() => _tab = i);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Scroll only the chip row, not the whole page.
      final box = _keys[i].currentContext?.findRenderObject();
      if (box != null && _chips.hasClients) {
        _chips.position.ensureVisible(box, alignment: 0.5, duration: const Duration(milliseconds: 200));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.appBar,
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v.abs() > 250) _go(_tab + (v < 0 ? 1 : -1));
        },
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 48), children: [
          ...widget.header,
          SizedBox(
            height: 56,
            child: SingleChildScrollView(
              controller: _chips,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                for (final (i, t) in widget.tabs.indexed)
                  Padding(
                    key: _keys[i],
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(label: Text(t), selected: _tab == i, showCheckmark: false, onSelected: (_) => _go(i)),
                  ),
              ]),
            ),
          ),
          ...widget.builder(context, _tab, _go),
        ]),
      ),
    );
  }
}

/// Label on the left, value on the right.
class InfoLine extends StatelessWidget {
  const InfoLine(this.label, this.value, {super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 2, child: Text(label, style: context.tt.bodySmall)),
          Expanded(flex: 3, child: Text(value, textAlign: TextAlign.right, style: context.tt.titleSmall)),
        ]),
      );
}

/// Small muted explanation text.
class Note extends StatelessWidget {
  const Note(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 0), child: Text(text, style: context.tt.bodySmall));
}

class CopyId extends StatelessWidget {
  const CopyId({super.key, required this.label, required this.id});
  final String label, id;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () {
          Clipboard.setData(ClipboardData(text: id));
          showToast(context, '$label copied');
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('ID: $id', style: context.tt.bodySmall),
            const SizedBox(width: 6),
            Icon(Icons.copy_rounded, size: 13, color: context.cs.onSurfaceVariant),
          ]),
        ),
      );
}

/// Bars, or a line with dots, for a short series.
class SeriesChart extends StatelessWidget {
  const SeriesChart({super.key, required this.values, this.line = false, this.startLabel, this.endLabel});
  final List<double> values;
  final bool line;
  final String? startLabel, endLabel;
  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return Padding(padding: const EdgeInsets.symmetric(vertical: 18), child: Text('No data yet.', style: context.tt.bodySmall));
    final top = values.reduce(math.max);
    return Column(children: [
      Align(alignment: Alignment.centerRight, child: Text('max ${top == top.roundToDouble() ? top.round() : top.toStringAsFixed(1)}', style: context.tt.labelSmall)),
      const SizedBox(height: 6),
      SizedBox(height: 96, width: double.infinity, child: CustomPaint(painter: _SeriesPainter(values, line, context.cs.primary, context.cs.outlineVariant))),
      if (startLabel != null || endLabel != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(startLabel ?? '', style: context.tt.labelSmall),
            Text(endLabel ?? '', style: context.tt.labelSmall),
          ]),
        ),
    ]);
  }
}

class _SeriesPainter extends CustomPainter {
  _SeriesPainter(this.values, this.line, this.color, this.grid);
  final List<double> values;
  final bool line;
  final Color color, grid;
  @override
  void paint(Canvas canvas, Size size) {
    final top = math.max(1.0, values.reduce(math.max));
    canvas.drawLine(Offset(0, size.height), Offset(size.width, size.height), Paint()..color = grid);
    final slot = size.width / values.length;
    double y(double v) => size.height - (v / top) * (size.height - 6);
    if (line) {
      final path = Path();
      for (var i = 0; i < values.length; i++) {
        final p = Offset(slot * i + slot / 2, y(values[i]));
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        canvas.drawCircle(p, 3.5, Paint()..color = color);
      }
      canvas.drawPath(path, Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);
    } else {
      final w = math.min(22.0, slot * 0.65);
      for (var i = 0; i < values.length; i++) {
        final h = math.max(2.0, size.height - y(values[i]));
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(slot * i + (slot - w) / 2, size.height - h, w, h), const Radius.circular(3)), Paint()..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(_SeriesPainter old) => old.values != values || old.color != color || old.line != line;
}

class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.fraction, required this.center, required this.caption, this.size = 78});
  final double fraction, size;
  final String center, caption;
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: size,
          height: size,
          child: Stack(alignment: Alignment.center, children: [
            SizedBox.expand(
              child: CircularProgressIndicator(value: fraction.clamp(0.0, 1.0).toDouble(), strokeWidth: 7, backgroundColor: context.cs.outlineVariant),
            ),
            Padding(padding: const EdgeInsets.all(12), child: FittedBox(child: Text(center, style: context.tt.titleMedium))),
          ]),
        ),
        const SizedBox(height: 8),
        Text(caption, style: context.tt.bodySmall),
      ]);
}

/// Rows of cells; the first column is wide, the rest are right aligned.
class DataTableCard extends StatelessWidget {
  const DataTableCard({super.key, required this.headers, required this.rows, this.flex});
  final List<String> headers;
  final List<DataRowItem> rows;
  final List<int>? flex;
  @override
  Widget build(BuildContext context) {
    final f = flex ?? [26, for (var i = 1; i < headers.length; i++) 9];
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(children: [
            for (final (i, h) in headers.indexed)
              Expanded(flex: f[i], child: Text(h.toUpperCase(), maxLines: 1, textAlign: i == 0 ? TextAlign.left : TextAlign.right, style: context.tt.labelSmall)),
          ]),
        ),
        for (final r in rows) ...[
          const Divider(height: 1),
          InkWell(
            onTap: r.onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(children: [
                Expanded(
                  flex: f[0],
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.titleSmall?.copyWith(fontSize: 13)),
                    if (r.subtitle != null) Text(r.subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.tt.bodySmall?.copyWith(fontSize: 11)),
                  ]),
                ),
                for (final (i, c) in r.cells.indexed)
                  Expanded(
                    flex: f[i + 1],
                    child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(c, style: context.tt.bodyMedium)),
                  ),
              ]),
            ),
          ),
        ],
      ]),
    );
  }
}

class DataRowItem {
  const DataRowItem(this.title, this.cells, {this.subtitle, this.onTap});
  final String title;
  final String? subtitle;
  final List<String> cells;
  final VoidCallback? onTap;
}

class LoadingBlock extends StatelessWidget {
  const LoadingBlock(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(28),
        child: Column(children: [const CircularProgressIndicator(), const SizedBox(height: 12), Text(text, style: context.tt.bodySmall)]),
      );
}
