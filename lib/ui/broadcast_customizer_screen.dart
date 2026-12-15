import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import '../broadcast/broadcast_service.dart';
import '../broadcast/overlay_snapshot.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/models.dart';
import '../domain/scorecard_text.dart';
import '../domain/session.dart';
import '../state/app_controller.dart';

const _bgColors = [0xFF0B1630, 0xFF0A192F, 0xFF121212, 0xFF191970, 0xFF1E1B4B, 0xFF311042, 0xFF14532D, 0xFF450A0A, 0xFF1F2937, 0xFF0F172A, 0xFF111315, 0xFF25292C, 0xFF0A2D63];
const _accentColors = [0xFF22C55E, 0xFF10B981, 0xFF2563EB, 0xFF3B82F6, 0xFF6366F1, 0xFF8B5CF6, 0xFFD97706, 0xFFF59E0B, 0xFFDC2626, 0xFFEF4444, 0xFFEC4899, 0xFF1E293B, 0xFF2DE37A, 0xFF1F73BF];
const _headerColors = [0xFFE9EBF0, 0xFFD1FAE5, 0xFFDBEAFE, 0xFFFEF3C7, 0xFFFCE7F3, 0xFFEDE9FE, 0xFFE2E8F0];
const _opacities = [1.0, 0.9, 0.75, 0.6, 0.5, 0.4, 0.25, 0.1];
const _modes = [('LIVE_SCORE', 'Score Bar'), ('INNINGS_SUMMARY', 'Summary'), ('BATTING_SCORECARD', 'Batting'), ('BOWLING_SCORECARD', 'Bowling')];
const _styles = [('CLASSIC', 'Classic'), ('BROADCAST_PRO', 'Fox Sports'), ('BROADCAST_BLUE', 'Sky Sports'), ('WORLD_CUP', 'World Cup')];

/// Scoreboard presets and colours, with a live preview drawn by the same renderer the stream uses.
class BroadcastCustomizerScreen extends StatefulWidget {
  const BroadcastCustomizerScreen({super.key});
  @override
  State<BroadcastCustomizerScreen> createState() => _BroadcastCustomizerScreenState();
}

class _BroadcastCustomizerScreenState extends State<BroadcastCustomizerScreen> {
  GraphicsSettings _settings = const GraphicsSettings({});
  Map<String, Object?> _values = {};
  int _slot = 1;
  String _mode = 'LIVE_SCORE';
  String? _sourceId; // null = first saved match, or the sample
  bool _sample = false;
  Uint8List? _png;
  String? _message;
  String? _ground;
  final _sponsor = TextEditingController();
  Timer? _renderDebounce;
  int _renderToken = 0;

  bool get _android => Platform.isAndroid;
  bool get _editable => _slot >= 1 && _slot <= 3;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _renderDebounce?.cancel();
    _sponsor.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    if (!_android) return;
    try {
      final dir = await getApplicationSupportDirectory();
      final f = File('${dir.path}/custom_ground.jfif');
      if (f.existsSync()) _ground = f.path;
      var s = await BroadcastService.getSettings();
      if (s.isAvailable(1)) s = await BroadcastService.loadPreset(1);
      _apply(s, activeSlot: 1);
    } catch (e) {
      if (mounted) setState(() => _message = 'Could not load graphics settings.');
    }
  }

  void _apply(GraphicsSettings s, {int? activeSlot}) {
    if (!mounted) return;
    setState(() {
      _settings = s;
      _slot = activeSlot ?? s.activePresetSlot;
      _values = s.values;
      _sponsor.text = (_values['sponsor'] as String?) ?? '';
    });
    _scheduleRender();
  }

  MatchSession? _session(AppController app) {
    if (_sample) return _sampleSession();
    final saved = app.savedMatches;
    if (saved.isEmpty) return _sampleSession();
    final pick = _sourceId == null ? saved.first : (saved.where((m) => m.id == _sourceId).firstOrNull ?? saved.first);
    return pick.session;
  }

  MatchSession? _sampleSession() {
    final a = Team(1, 'Lions CC', const [Player(1, 'Hassan Ali'), Player(2, 'Ahmed Raza')]);
    final b = Team(2, 'Falcons CC', const [Player(3, 'Mohammad Salman'), Player(4, 'Usman Tariq')]);
    final setup = MatchSetup(rules: MatchRules(oversPerInnings: 20), teamA: a, teamB: b, battingFirstTeamId: 1);
    final r = MatchSession.start(setup, 1, 2, 3);
    return r is SessionApplied ? r.session : null;
  }

  void _scheduleRender() {
    _renderDebounce?.cancel();
    _renderDebounce = Timer(const Duration(milliseconds: 55), () {
      if (mounted) _render();
    });
  }

  Future<void> _render({String? previous, double progress = 1}) async {
    if (!_android) return;
    final session = _session(context.read<AppController>());
    if (session == null) return;
    final token = ++_renderToken;
    final bytes = await BroadcastService.renderPreview(
      snapshot: buildOverlaySnapshot(session),
      values: _values,
      mode: _mode,
      previousMode: previous,
      progress: progress,
      groundPath: _ground,
    );
    if (mounted && token == _renderToken && bytes != null) setState(() => _png = bytes);
  }

  void _setMode(String mode) {
    if (mode == _mode) return;
    setState(() {
      _mode = mode;
    });
    // Avoid firing seven expensive platform renders for one tap.
    _scheduleRender();
  }

  Future<void> _loadPreset(int slot) async {
    setState(() {
      _slot = slot;
      _message = 'Loading ${GraphicsSettings.presetName(slot)}...';
    });
    try {
      final s = await BroadcastService.loadPreset(slot);
      _apply(s, activeSlot: slot);
      if (mounted) setState(() => _message = 'Loaded ${GraphicsSettings.presetName(slot)}');
    } catch (_) {
      if (mounted) setState(() => _message = 'Could not load this preset. Please try again.');
    }
  }

  void _set(String key, Object? value) {
    setState(() {
      _values = {..._values, key: value};
      _message = null;
    });
    _scheduleRender();
  }

  int _color(String key, int fallback) => ((_values[key] as num?)?.toInt() ?? fallback) & 0xFFFFFFFF;

  Future<void> _style(String name, String label) async {
    setState(() => _message = 'Applying $label...');
    try {
      final s = await BroadcastService.applyLayout(name);
      if (!mounted) return;
      setState(() {
        _settings = s;
        _values = s.values;
        _message = 'Style: $label. Colours set to match; change them below if you like.';
      });
      _scheduleRender();
    } catch (_) {
      if (mounted) setState(() => _message = 'Could not apply this style. Please try again.');
    }
  }

  Future<void> _save() async {
    final app = context.read<AppController>();
    setState(() => _message = 'Saving preset...');
    if (app.scoringAsSecondPhone) {
      app.sendRemoteBroadcastCommand('graphics', _values);
      setState(() => _message = 'Graphics sent to the camera phone.');
      return;
    }
    try {
      final s = await BroadcastService.savePreset(_slot, _values);
      if (!mounted) return;
      setState(() {
        _settings = s;
        _message = 'Saved successfully to Preset $_slot!';
      });
    } catch (_) {
      if (mounted) setState(() => _message = 'Could not save this preset. Please try again.');
    }
  }


  // ---- widgets ----------------------------------------------------------------------------

  Widget _swatches(String key, List<int> colors, int fallback) {
    final current = _color(key, fallback);
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final c in colors)
        GestureDetector(
          onTap: () => _set(key, c),
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: Color(c),
              shape: BoxShape.circle,
              border: Border.all(color: current == c ? context.cs.primary : context.cs.outline, width: current == c ? 3 : 1),
            ),
          ),
        ),
    ]);
  }

  Widget _opacityChips(String key) {
    final current = (_values[key] as num?)?.toDouble() ?? 1.0;
    return Wrap(spacing: 8, runSpacing: 4, children: [
      for (final o in _opacities)
        ChoiceChip(label: Text('${(o * 100).round()}%'), selected: (current - o).abs() < 0.01, onSelected: (_) => _set(key, o)),
    ]);
  }

  Widget _toggle(String title, String sub, String key) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(sub),
        value: (_values[key] as bool?) ?? false,
        onChanged: (v) => _set(key, v),
      );

  Widget _label(String text) => Padding(padding: const EdgeInsets.only(top: 12, bottom: 8), child: Text(text, style: context.tt.titleSmall));

  Widget _pad(List<Widget> children) => Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children));

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final saved = app.savedMatches;
    final scoreBar = _mode == 'LIVE_SCORE';
    final readOnlyText = _slot == 0 ? 'Default preset is read-only. Select Preset 1, 2, or 3 above to save custom changes.' : '${GraphicsSettings.presetName(_slot)} is a built-in preset and is read-only. Select Preset 1, 2, or 3 above to save your own changes.';
    final layout = (_values['layout'] as String?) ?? 'CLASSIC';

    return Scaffold(
      appBar: AppBar(title: const Text('Scoreboard Presets & Customizer')),
      body: Column(children: [
        // Kept outside the scrolling controls so the live preview remains visible while editing.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TableCard(title: 'Live Overlay Preview', children: [
            _pad([
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final (m, l) in _modes)
                  ChoiceChip(label: Text(l), selected: _mode == m, onSelected: _android ? (_) => _setMode(m) : null),
              ]),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ColoredBox(
                    color: Colors.black,
                    child: _png == null
                        ? const Center(child: CircularProgressIndicator())
                        : Image.memory(_png!, fit: BoxFit.cover, gaplessPlayback: true),
                  ),
                ),
              ),
            ]),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
            Text('Manage up to 3 presets & default style', style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant)),
            const SizedBox(height: 12),
            if (!_android) const AppCard(child: Text('The scoreboard designer works on Android only.')),
            TableCard(title: 'Scoreboard Presets', children: [
          _pad([
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final slot in [1, 2, 3, 0, 4, 5, 6])
                ChoiceChip(label: Text(slot == 0 ? 'Default' : GraphicsSettings.presetName(slot)), selected: _slot == slot, onSelected: _android ? (_) => _loadPreset(slot) : null),
            ]),
            if (_message != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_message!, style: context.tt.bodySmall?.copyWith(color: context.cs.primary))),
          ]),
        ]),
        if (_editable) ...[
          const SizedBox(height: 12),
          TableCard(title: 'Scoreboard Style', children: [
            _pad([
              Wrap(spacing: 8, runSpacing: 8, children: [for (final (n, l) in _styles) ChoiceChip(label: Text(l), selected: layout == n, onSelected: (_) => _style(n, l))]),
              const SizedBox(height: 8),
              Text('Fox Sports restyles the score bar and all the cards. Sky Sports restyles only the score bar; the cards stay Classic. World Cup restyles the score bar and all the cards in its own fixed colours. Save it in a preset to keep it.', style: context.tt.bodySmall),
            ]),
          ]),
        ],
        const SizedBox(height: 12),
        TableCard(title: 'Scorecard Source', children: [
          _pad([
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceChip(
                label: const Text('Sample Match'),
                selected: _sample || saved.isEmpty,
                onSelected: (_) {
                  setState(() => _sample = true);
                  _scheduleRender();
                },
              ),
              for (final m in saved)
                ChoiceChip(
                  label: Text(ScorecardText.title(m.session)),
                  selected: !_sample && saved.isNotEmpty && (_sourceId ?? saved.first.id) == m.id,
                  onSelected: (_) {
                    setState(() {
                      _sample = false;
                      _sourceId = m.id;
                    });
                    _scheduleRender();
                  },
                ),
            ]),
          ]),
        ]),
        if (_editable && scoreBar) ...[
          const SizedBox(height: 12),
          TableCard(title: 'Scorebar Background Theme', children: [_pad([_swatches('background', _bgColors, 0xFF0B1630), _label('Opacity Level'), _opacityChips('opacity')])]),
          const SizedBox(height: 12),
          TableCard(title: 'Scorebar Elements', children: [
            _pad([
              _toggle('Show Team Logos', 'Display team crests on scorebar edges', 'logos'),
              _toggle('Show Recent Deliveries', 'Display ball chips for current over', 'thisOver'),
              const SizedBox(height: 6),
              TextField(
                controller: _sponsor,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Custom Sponsor / Channel Tagline', hintText: 'e.g. LOCAL CRICKET LIVE STREAM'),
                onChanged: (v) => _set('sponsor', v),
              ),
            ]),
          ]),
          const SizedBox(height: 12),
          TableCard(title: 'Scorebar Accent & Highlights', children: [_pad([_swatches('accent', _accentColors, 0xFF22C55E)])]),
        ],
        if (_editable && !scoreBar) ...[
          const SizedBox(height: 12),
          TableCard(title: 'Scorecard Background Theme', children: [_pad([_swatches('cardBackground', _bgColors, 0xFF0B1630), _label('Opacity Level'), _opacityChips('cardOpacity')])]),
          const SizedBox(height: 12),
          TableCard(title: 'Scorecard & Tables', children: [
            _pad([
              Text('Table Header Tint', style: context.tt.titleSmall),
              const SizedBox(height: 8),
              _swatches('cardHeader', _headerColors, 0xFFE9EBF0),
              const SizedBox(height: 6),
              _toggle('Compact Table Rows', 'Tighter row height for more players', 'compactRows'),
              _toggle('Show Yet To Bat', 'Include un-batted players footer', 'yetToBat'),
              _toggle('Show Card Footer', 'Include extras and total score footer', 'cardFooter'),
            ]),
          ]),
        ],
        const SizedBox(height: 16),
        if (_editable)
          FilledButton(onPressed: _android ? _save : null, child: Text('Save to Preset $_slot'))
        else
          Text(readOnlyText, style: context.tt.bodySmall?.copyWith(color: context.cs.onSurfaceVariant)),
            const SizedBox(height: 24),
          ]),
        ),
      ]),
    );
  }
}
