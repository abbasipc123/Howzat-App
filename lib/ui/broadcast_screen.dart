import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import '../broadcast/broadcast_hub.dart';
import '../broadcast/broadcast_service.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/session.dart';
import '../state/app_controller.dart';
import 'broadcast_lineup_picker.dart';
import 'broadcast_scoring_pad.dart';
import 'go_live_dialog.dart';

const liveRed = Color(0xFFDC2626);

/// The "Go live" / "● LIVE" button the scoring screen shows.
class BroadcastPill extends StatelessWidget {
  const BroadcastPill({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final second = app.scoringAsSecondPhone;
    final live = second || context.watch<BroadcastHub>().isActive;
    return Material(
      color: live ? liveRed : context.cs.surfaceContainerHighest,
      shape: StadiumBorder(side: live ? BorderSide.none : BorderSide(color: context.cs.outlineVariant)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        // The second scorer scores a match the other phone is filming: only the red badge there.
        onTap: second ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BroadcastScreen())),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: live ? 12 : 16, vertical: 6),
          child: Text(
            live ? '● LIVE' : 'GO\nLIVE',
            textAlign: TextAlign.center,
            style: context.tt.labelMedium?.copyWith(fontWeight: FontWeight.bold, height: 1.15, color: live ? Colors.white : context.cs.onSurface),
          ),
        ),
      ),
    );
  }
}

/// One-phone broadcast: the camera picture on the left, the scoring pad on the right.
/// Scoring here is the same scoring as everywhere else.
class BroadcastScreen extends StatefulWidget {
  const BroadcastScreen({super.key});
  @override
  State<BroadcastScreen> createState() => _BroadcastScreenState();
}

class _BroadcastScreenState extends State<BroadcastScreen> {
  late final BroadcastHub _hub;
  final _previewKey = GlobalKey();
  GraphicsSettings _settings = const GraphicsSettings({});
  bool _granted = false;
  bool _choosingLineup = false;
  Timer? _clock;

  bool get _android => Platform.isAndroid;

  @override
  void initState() {
    super.initState();
    _hub = context.read<BroadcastHub>();
    _hub.addListener(_reloadSettings);
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    // Seconds on air, ticking only while live.
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _hub.status.liveSince != null) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _hub.screenOpened();
      _reloadSettings();
      _askPermissions();
    });
  }

  @override
  void dispose() {
    // Leaving this page never stops a running stream; it only lets go of the preview.
    _clock?.cancel();
    _hub.removeListener(_reloadSettings);
    _hub.screenClosed();
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    super.dispose();
  }

  Future<void> _reloadSettings() async {
    if (!_android) return;
    try {
      final settings = await BroadcastService.getSettings();
      if (mounted) setState(() => _settings = settings);
    } catch (_) {}
  }

  Future<void> _askPermissions() async {
    if (!_android) return;
    final result = await [Permission.camera, Permission.microphone].request();
    if (!mounted) return;
    setState(() => _granted = result.values.every((p) => p.isGranted));
    if (_granted) await BroadcastService.startPreview();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final hub = context.watch<BroadcastHub>();
    final session = app.session;
    if (session == null) {
      // Nothing to broadcast. Go back instead of showing an empty screen.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      });
      return const Scaffold(body: SizedBox.shrink());
    }
    final lineup = _choosingLineup && session.status == MatchStatus.inningsBreak;

    return PopScope(
      canPop: !lineup,
      onPopInvoked: (didPop) {
        if (!didPop) setState(() => _choosingLineup = false);
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Stack(children: [
              Positioned.fill(child: LayoutBuilder(builder: (context, box) => _layout(context, box, app, hub, session))),
              // Choosing the second-innings lineup happens over this screen, so the stream is never interrupted.
              if (lineup) Positioned.fill(child: BroadcastLineupPicker(onClose: () => setState(() => _choosingLineup = false))),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _layout(BuildContext context, BoxConstraints box, AppController app, BroadcastHub hub, MatchSession session) {
    // While the other phone scores, the camera keeps its 16:9 size on the left and the rest is a control panel.
    final otherScoring = app.otherPhoneScoring;
    final panelWidth = math.min(math.max(box.maxWidth - box.maxHeight * (16 / 9) - 12, box.maxWidth * 0.38), box.maxWidth * 0.44);
    final pictureWidth = math.max(math.min(box.maxHeight * (16 / 9), box.maxWidth - panelWidth - 12), 240.0);
    final camera = _camera(context, hub);

    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (otherScoring)
        SizedBox(width: pictureWidth, child: AspectRatio(aspectRatio: 16 / 9, child: camera))
      else
        Expanded(child: SizedBox(height: box.maxHeight, child: camera)),
      const SizedBox(width: 12),
      if (otherScoring)
        Expanded(child: SizedBox(height: box.maxHeight, child: _otherPhonePanel(context, app, hub, session)))
      else
        SizedBox(width: panelWidth, height: box.maxHeight, child: _scoringPanel(context, app, hub, session)),
    ]);
  }

  // ---- Camera --------------------------------------------------------------------------------

  Widget _camera(BuildContext context, BroadcastHub hub) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: ColoredBox(
        color: Colors.black,
        child: Stack(children: [
          Positioned.fill(
            child: _granted
                ? Center(child: AspectRatio(aspectRatio: 16 / 9, child: _Preview(key: _previewKey)))
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(
                          _android ? 'Camera and microphone are needed to go live.' : 'Live broadcast is supported on Android only.',
                          style: context.tt.bodyMedium?.copyWith(color: Colors.white),
                          textAlign: TextAlign.center,
                        ),
                        if (_android) ...[const SizedBox(height: 10), FilledButton(onPressed: _askPermissions, child: const Text('Allow'))],
                      ]),
                    ),
                  ),
          ),
          Positioned(
            left: 10,
            top: 10,
            child: Row(children: [_statusChip(context, hub), const SizedBox(width: 6), _presetPicker(context)]),
          ),
        ]),
      ),
    );
  }

  Widget _chip(BuildContext context, String text, Color background) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: context.tt.labelMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.bold)),
      );

  Widget _statusChip(BuildContext context, BroadcastHub hub) {
    final s = hub.status;
    final label = s.reconnecting
        ? 'RECONNECTING'
        : switch (s.state) {
            'live' => 'LIVE',
            'preparing' || 'connecting' => 'CONNECTING',
            'stopping' => 'STOPPING',
            'failed' => 'OFFLINE',
            _ => 'PREVIEW',
          };
    final color = s.reconnecting
        ? const Color(0xFFD97706)
        : (s.state == 'live' ? liveRed : (s.isFailed ? const Color(0xFF7F1D1D) : const Color(0xCC000000)));
    final since = s.liveSince;
    final showTime = s.state == 'live' && since != null && !s.reconnecting;
    return _chip(context, showTime ? '● $label  ${_elapsed(DateTime.now().millisecondsSinceEpoch - since!)}' : label, color);
  }

  String _elapsed(int millis) {
    final total = math.max(0, millis ~/ 1000);
    final h = total ~/ 3600, m = (total % 3600) ~/ 60, s = total % 60;
    String two(int n) => n.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  /// Lists Default, any saved Preset 1-3 and the built-in looks. Picking one applies it at once.
  Widget _presetPicker(BuildContext context) {
    final shown = _settings.isAvailable(_settings.activePresetSlot) ? _settings.activePresetSlot : 0;
    final saved = _settings.savedSlots;
    return PopupMenuButton<int>(
      tooltip: 'Scoreboard preset',
      padding: EdgeInsets.zero,
      onSelected: (slot) async {
        final settings = await BroadcastService.loadPreset(slot);
        if (mounted) setState(() => _settings = settings);
      },
      itemBuilder: (_) => [
        for (final slot in [0, ...saved, ...GraphicsSettings.builtInNames.keys])
          PopupMenuItem(value: slot, child: Text('${slot == shown ? '✓ ' : ''}${GraphicsSettings.presetName(slot)}')),
        if (saved.isEmpty) const PopupMenuItem<int>(enabled: false, child: Text('No saved presets yet')),
      ],
      child: _chip(context, '${GraphicsSettings.presetName(shown)} ▾', const Color(0xCC000000)),
    );
  }

  // ---- Right-hand panels ---------------------------------------------------------------------

  Widget _topBar(BuildContext context, BroadcastHub hub, MatchSession session) {
    final setup = session.currentInnings.setup;
    return Row(children: [
      IconButton(tooltip: 'Back', visualDensity: VisualDensity.compact, onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.arrow_back_rounded)),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Live broadcast', style: context.tt.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text('${setup.battingTeam.name} vs ${setup.bowlingTeam.name}', style: context.tt.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      ),
      if (!hub.isActive && _android) OutlinedButton(onPressed: BroadcastService.switchCamera, child: const Text('Flip')),
    ]);
  }

  Widget _secondAndLiveRow(BuildContext context, BroadcastHub hub, MatchSession session) {
    return Row(children: [
      SizedBox(
        width: 112,
        height: 40,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6), shape: _shape),
          onPressed: _secondScorerDialog,
          child: const Text('2nd scorer', maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
        ),
      ),
      const SizedBox(width: 6),
      Expanded(child: SizedBox(height: 40, child: _liveButton(context, hub, session))),
    ]);
  }

  static final _shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));

  Widget _liveButton(BuildContext context, BroadcastHub hub, MatchSession session) {
    final s = hub.status;
    switch (s.state) {
      case 'preparing' || 'connecting':
        return OutlinedButton(
          style: OutlinedButton.styleFrom(shape: _shape),
          onPressed: BroadcastService.stop,
          child: Text(s.reconnecting ? 'Reconnecting… Cancel' : 'Connecting… Cancel'),
        );
      case 'live':
        return FilledButton(
          style: FilledButton.styleFrom(backgroundColor: context.cs.surfaceContainerHighest, foregroundColor: liveRed, shape: _shape),
          onPressed: _confirmStop,
          child: const Text('Stop broadcast', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        );
      case 'stopping':
        return OutlinedButton(style: OutlinedButton.styleFrom(shape: _shape), onPressed: null, child: const Text('Stopping…'));
      default:
        return FilledButton(
          style: FilledButton.styleFrom(backgroundColor: liveRed, foregroundColor: Colors.white, shape: _shape),
          onPressed: !_android
              ? null
              : () {
                  if (!_granted) {
                    _askPermissions();
                    return;
                  }
                  final setup = session.setup;
                  showDialog<void>(
                    context: context,
                    barrierDismissible: false,
                    builder: (_) => GoLiveDialog(defaultTitle: '${setup.teamA.name} vs ${setup.teamB.name} - Live Cricket'),
                  );
                },
          child: Text(s.isFailed ? 'Try again' : 'Go live', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        );
    }
  }

  /// Short notices: a tall error banner would squeeze the scoring pad.
  List<Widget> _notices(BuildContext context, BroadcastHub hub) {
    final s = hub.status;
    Widget notice(String text, Color color, String action, VoidCallback onAction) => Container(
          margin: const EdgeInsets.only(top: 4),
          decoration: BoxDecoration(color: color.withOpacity(0.10), borderRadius: BorderRadius.circular(12), border: Border.all(color: color.withOpacity(0.28))),
          child: Row(children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.tt.bodySmall?.copyWith(color: color)),
              ),
            ),
            SizedBox(height: 32, child: TextButton(onPressed: onAction, child: Text(action))),
          ]),
        );
    return [
      if (s.isFailed)
        notice('${s.error ?? 'The broadcast failed.'}${s.detail == null ? '' : ' — ${s.detail}'}', context.cs.error, 'Dismiss', BroadcastService.dismissError),
      if (s.notice != null) notice(s.notice!, context.cs.primary, 'OK', BroadcastService.clearNotice),
    ];
  }

  /// Live / Batting / Bowling / Summary: which graphic is drawn over the camera picture.
  Widget _overlayModeRow(BuildContext context, BroadcastHub hub) {
    const modes = [('LIVE_SCORE', 'Live'), ('BATTING_SCORECARD', 'Batting'), ('BOWLING_SCORECARD', 'Bowling'), ('INNINGS_SUMMARY', 'Summary')];
    const padding = EdgeInsets.symmetric(horizontal: 2);
    return Row(children: [
      for (final (i, (mode, label)) in modes.indexed) ...[
        if (i > 0) const SizedBox(width: 4),
        Expanded(
          child: SizedBox(
            height: 34,
            child: hub.status.overlayMode == mode
                ? FilledButton(style: FilledButton.styleFrom(padding: padding), onPressed: () {}, child: Text(label, maxLines: 1, softWrap: false))
                : OutlinedButton(
                    style: OutlinedButton.styleFrom(padding: padding),
                    onPressed: _android ? () => BroadcastService.setOverlayMode(mode) : null,
                    child: Text(label, maxLines: 1, softWrap: false),
                  ),
          ),
        ),
      ],
    ]);
  }

  Widget _scoringPanel(BuildContext context, AppController app, BroadcastHub hub, MatchSession session) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _topBar(context, hub, session),
      const SizedBox(height: 4),
      _secondAndLiveRow(context, hub, session),
      ..._notices(context, hub),
      const SizedBox(height: 4),
      _overlayModeRow(context, hub),
      const SizedBox(height: 4),
      Expanded(
        child: switch (session.status) {
          MatchStatus.firstInnings || MatchStatus.secondInnings => const BroadcastScoringPad(),
          MatchStatus.inningsBreak => _inningsBreak(context, app, session),
          MatchStatus.complete => _complete(context, app, session),
        },
      ),
    ]);
  }

  Widget _inningsBreak(BuildContext context, AppController app, MatchSession session) {
    final state = session.currentState;
    return ListView(children: [
      Text('Innings break', style: context.tt.titleLarge),
      const SizedBox(height: 8),
      Text(
        '${session.currentInnings.setup.battingTeam.name} finished on ${state.totalRuns}/${state.wickets}. '
        '${session.setup.secondBattingTeam.name} need ${state.totalRuns + 1} to win.',
        style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant),
      ),
      const SizedBox(height: 8),
      Text('The broadcast keeps running while you set up the second innings.', style: context.tt.bodySmall),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: OutlinedButton(onPressed: app.undo, child: const Text('Undo', maxLines: 1))),
        const SizedBox(width: 8),
        Expanded(flex: 2, child: FilledButton(onPressed: () => setState(() => _choosingLineup = true), child: const Text('Start second innings', maxLines: 1))),
      ]),
    ]);
  }

  Widget _complete(BuildContext context, AppController app, MatchSession session) {
    return ListView(children: [
      Text(session.resultText() ?? 'Match complete', style: context.tt.titleLarge),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: OutlinedButton(onPressed: app.undo, child: const Text('Undo last ball', maxLines: 1))),
        const SizedBox(width: 8),
        Expanded(
          child: FilledButton(
            onPressed: () {
              BroadcastService.stop();
              app.closeMatch();
            },
            child: const Text('Finish', maxLines: 1),
          ),
        ),
      ]),
    ]);
  }

  Widget _otherPhonePanel(BuildContext context, AppController app, BroadcastHub hub, MatchSession session) {
    final setup = session.currentInnings.setup;
    final state = session.currentState;
    return ListView(children: [
      _topBar(context, hub, session),
      const SizedBox(height: 6),
      _secondAndLiveRow(context, hub, session),
      ..._notices(context, hub),
      const SizedBox(height: 6),
      AppCard(
        radius: 12,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        color: context.cs.surfaceContainerHighest,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('SCORING ON THE OTHER PHONE', style: context.tt.labelSmall?.copyWith(color: context.cs.primary)),
          if (app.secondScorerName != null) Text('@${app.secondScorerName}', style: context.tt.titleSmall),
          Text('${setup.battingTeam.name}  ${state.totalRuns}/${state.wickets}  (${state.oversText} ov)', style: context.tt.bodyMedium),
        ]),
      ),
      const SizedBox(height: 6),
      _overlayModeRow(context, hub),
      const SizedBox(height: 6),
      SizedBox(height: 44, child: FilledButton(onPressed: app.takeBackScoring, child: const Text('Take over scoring', maxLines: 1))),
    ]);
  }

  // ---- Dialogs -------------------------------------------------------------------------------

  Future<void> _confirmStop() async {
    final stop = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Stop the broadcast?'),
        content: const Text('Viewers will see the stream end. You can go live again afterwards.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep going')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Stop')),
        ],
      ),
    );
    if (stop == true) await BroadcastService.stop();
  }

  Future<void> _secondScorerDialog() async {
    final typed = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (c) => Consumer<AppController>(
        builder: (c, app, _) {
          final current = app.secondScorerName;
          return AlertDialog(
            scrollable: true,
            title: const Text('Second scorer'),
            content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (current != null) ...[
                Text('Scorer: @$current', style: c.tt.titleSmall),
                const SizedBox(height: 8),
                Text("They see this match under \"You're the scorer\" on their Home screen. While they score, this phone shows the camera full screen.", style: c.tt.bodySmall),
              ] else ...[
                Text('Type the username of the person who will score from their own phone. They can find it on their Account page. Public sharing must be on.', style: c.tt.bodySmall),
                const SizedBox(height: 8),
                TextField(controller: typed, autocorrect: false, decoration: const InputDecoration(labelText: "Scorer's username")),
              ],
              if (app.secondScorerMessage != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(app.secondScorerMessage!, style: c.tt.bodySmall?.copyWith(color: c.cs.error))),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close')),
              current == null
                  ? TextButton(onPressed: () => app.addSecondScorer(typed.text), child: const Text('Add scorer'))
                  : TextButton(onPressed: app.removeSecondScorer, child: Text('Remove scorer', style: TextStyle(color: c.cs.error))),
            ],
          );
        },
      ),
    );
    if (mounted) context.read<AppController>().secondScorerMessage = null;
  }
}

/// The camera picture. Hybrid composition, because RootEncoder draws on an Android SurfaceView.
class _Preview extends StatelessWidget {
  const _Preview({super.key});
  static const _type = 'howzat/broadcast_preview';

  @override
  Widget build(BuildContext context) {
    return PlatformViewLink(
      viewType: _type,
      surfaceFactory: (context, controller) => AndroidViewSurface(
        controller: controller as AndroidViewController,
        gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
        hitTestBehavior: PlatformViewHitTestBehavior.opaque,
      ),
      onCreatePlatformView: (params) {
        final controller = PlatformViewsService.initExpensiveAndroidView(
          id: params.id,
          viewType: _type,
          layoutDirection: TextDirection.ltr,
          creationParamsCodec: const StandardMessageCodec(),
          onFocus: () => params.onFocusChanged(true),
        );
        controller
          ..addOnPlatformViewCreatedListener(params.onPlatformViewCreated)
          ..create();
        return controller;
      },
    );
  }
}
