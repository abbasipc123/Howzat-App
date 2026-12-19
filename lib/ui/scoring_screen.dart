import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/models.dart';
import '../domain/scorecard_text.dart';
import '../domain/scoring.dart';
import '../domain/session.dart';
import 'match_card.dart' show TeamLogoByName;
import 'match_tabs.dart' show figureHeaderRow, figureCells;
import '../state/app_controller.dart';
import 'lineup_screen.dart';
import 'share_exports.dart';
import 'broadcast_screen.dart';
import 'broadcast_customizer_screen.dart';
import 'edit_balls_screen.dart';
import 'match_tabs.dart';
import '../domain/insights.dart';

enum BallMode {
  normal('Normal'),
  wide('Wide'),
  noBall('No-ball'),
  bye('Bye'),
  legBye('Leg-bye'),
  noBallBye('NB + bye'),
  noBallLegBye('NB + leg-bye');

  const BallMode(this.label);
  final String label;
}

Delivery buildDelivery(BallMode mode, int runs, {DismissalType? wicket, int? outBatterId, required int strikerId, int? fielderId}) {
  final boundary = runs == 4 || runs == 6;
  if (wicket == null) {
    return switch (mode) {
      BallMode.normal => Delivery(runsOffBat: runs, isBoundary: boundary),
      BallMode.wide => Delivery(extra: ExtraType.wide, extraRuns: runs),
      BallMode.noBall => Delivery(extra: ExtraType.noBall, runsOffBat: runs, isBoundary: boundary),
      BallMode.bye => Delivery(extra: ExtraType.bye, extraRuns: runs),
      BallMode.legBye => Delivery(extra: ExtraType.legBye, extraRuns: runs),
      BallMode.noBallBye => Delivery(extra: ExtraType.noBallBye, extraRuns: runs),
      BallMode.noBallLegBye => Delivery(extra: ExtraType.noBallLegBye, extraRuns: runs),
    };
  }
  final extra = switch (mode) {
    BallMode.normal => ExtraType.none,
    BallMode.wide => ExtraType.wide,
    BallMode.noBall => ExtraType.noBall,
    BallMode.noBallBye => ExtraType.noBallBye,
    BallMode.noBallLegBye => ExtraType.noBallLegBye,
    BallMode.bye => ExtraType.bye,
    BallMode.legBye => ExtraType.legBye,
  };
  final completed = wicket.canInvolveNonStriker ? runs : 0;
  final running = extra == ExtraType.wide || extra == ExtraType.bye || extra == ExtraType.legBye || extra == ExtraType.noBallBye || extra == ExtraType.noBallLegBye;
  final outId = wicket.canInvolveNonStriker ? (outBatterId ?? strikerId) : strikerId;
  return Delivery(
    extra: extra,
    runsOffBat: running ? 0 : completed,
    extraRuns: running ? completed : 0,
    wicket: Wicket(wicket, outId, wicket.takesFielder ? fielderId : null),
  );
}

class ScoringScreen extends StatefulWidget {
  const ScoringScreen({super.key});
  @override
  State<ScoringScreen> createState() => _ScoringScreenState();
}

class _ScoringScreenState extends State<ScoringScreen> {
  BallMode _mode = BallMode.normal;

  void _run(AppController app, InningsState st, int runs) {
    final d = buildDelivery(_mode, runs, strikerId: st.strikerId!);
    if (app.score(d)) {
      setState(() => _mode = BallMode.normal);
    } else {
      showToast(context, app.message ?? 'Not allowed');
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final s = app.session;
    if (s == null) {
      // The match was closed (for example the camera phone took over): leave this screen.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && Navigator.canPop(context)) Navigator.pop(context);
      });
      return const Scaffold(body: SizedBox.shrink());
    }
    final rec = s.currentInnings;
    final st = rec.state;
    final bat = rec.setup.battingTeam, bowl = rec.setup.bowlingTeam;
    String nm(Team t, int? id) => id == null ? '-' : (t.playerById(id)?.name ?? '?');

    Widget body;
    if (s.status == MatchStatus.inningsBreak) {
      body = _breakCard(context, s);
    } else if (s.status == MatchStatus.complete) {
      body = _resultCard(context, s);
    } else if (st.needsNewBatter) {
      body = _picker(context, 'Next batter', 'Who walks in?', st.unusedBatterIds.map((id) => bat.playerById(id)!).toList(), (p) => app.selectBatter(p.id));
    } else if (st.needsNewBowler) {
      final eligible = bowl.players.where((p) {
        final balls = st.bowlerStats[p.id]?.legalBalls ?? 0;
        return p.id != st.lastOverBowlerId && balls < st.rules.bowlerOverLimit * st.rules.ballsPerOver;
      }).toList();
      body = _picker(context, 'Next over', 'Choose the bowler', eligible, (p) => app.selectBowler(p.id),
          subtitle: (p) {
        final b = st.bowlerStats[p.id];
        return b == null ? null : '${b.oversText(st.rules.ballsPerOver)}-${b.maidens}-${b.runsConceded}-${b.wickets}';
      });
    } else if (app.otherPhoneScoring) {
      body = _otherPhoneCard(context, app);
    } else {
      body = _pad(context, app, st, rec);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(ScorecardText.title(s), style: context.tt.titleMedium),
        actions: [
          const Padding(padding: EdgeInsets.only(right: 8), child: BroadcastPill()),
          Padding(
            padding: const EdgeInsets.only(right: 2),
            child: FilledButton.tonal(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MatchMoreScreen())),
              style: FilledButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 16), shape: const StadiumBorder()),
              child: const Text('More'),
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'share') Share.share(ScorecardText.build(s));
              if (v == 'pdf') shareMatchPdf(context, s);
              if (v == 'image') shareMatchCard(context, s);
              if (v == 'scorer') _secondScorerSheet(context);
              if (v == 'edit') Navigator.push(context, MaterialPageRoute(builder: (_) => const EditBallsScreen()));
              if (v == 'add') {
                final team = await showModalBottomSheet<Team>(
                  context: context,
                  builder: (c) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final t in [s.setup.teamA, s.setup.teamB]) ListTile(title: Text('Add player to ${t.name}'), onTap: () => Navigator.pop(c, t)),
                  ])),
                );
                if (team == null || !context.mounted) return;
                final name = await promptText(context, title: 'Add player to ${team.name}', hint: 'Player name');
                if (name == null || !context.mounted) return;
                final err = app.addPlayerDuringMatch(team.id, name);
                if (err != null) showToast(context, err);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'share', child: Text('Share scorecard text')),
              PopupMenuItem(value: 'pdf', child: Text('Share scorecard as PDF')),
              PopupMenuItem(value: 'image', child: Text('Share result as image')),
              PopupMenuItem(value: 'add', child: Text('Add player')),
              PopupMenuItem(value: 'edit', child: Text('Edit earlier deliveries')),
              PopupMenuItem(value: 'scorer', child: Text('Second scorer')),
            ],
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
        if (app.scoringAsSecondPhone)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AppCard(
              color: context.cs.primaryContainer.withOpacity(0.5),
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Icon(Icons.group_rounded, color: context.cs.primary, size: 18),
                const SizedBox(width: 10),
                Expanded(child: Text("You're scoring someone else's match. Nothing is saved on this phone.", style: context.tt.bodySmall)),
              ]),
            ),
          ),
        if (app.scoringAsSecondPhone) ...[_cameraControls(context, app), const SizedBox(height: 12)],
        _scoreHero(context, s, rec),
        const SizedBox(height: 12),
        if (st.strikerId != null || st.nonStrikerId != null) _crease(context, rec, nm),
        const SizedBox(height: 12),
        if (st.bowlerId != null) _bowlerCard(context, rec),
        const SizedBox(height: 12),
        LastTenStrip(session: s, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EditBallsScreen()))),
        const SizedBox(height: 16),
        body,
        if (app.saveWarning != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(app.saveWarning!, style: TextStyle(color: context.cs.error))),
      ]),
    );
  }

  // ----------------------------------------------------------------- camera phone controls
  Widget _cameraControls(BuildContext context, AppController app) {
    const presets = [(0, 'Default'), (1, 'Preset 1'), (2, 'Preset 2'), (3, 'Preset 3'), (4, 'Fox Sports'), (5, 'Sky Sports'), (6, 'World Cup')];
    const modes = [('LIVE_SCORE', 'Live'), ('BATTING_SCORECARD', 'Batting'), ('BOWLING_SCORECARD', 'Bowling'), ('INNINGS_SUMMARY', 'Summary')];
    return AppCard(
      padding: const EdgeInsets.all(8),
      child: Row(children: [
        Expanded(child: OutlinedButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BroadcastCustomizerScreen())), child: const Text('Graphics'))),
        const SizedBox(width: 6),
        Expanded(
          child: PopupMenuButton<int>(
            onSelected: (slot) => app.sendRemoteBroadcastCommand('preset', {'slot': slot}),
            itemBuilder: (_) => [for (final (slot, name) in presets) PopupMenuItem(value: slot, child: Text(name))],
            child: const IgnorePointer(child: OutlinedButton(onPressed: null, child: Text('Preset ▾'))),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: PopupMenuButton<String>(
            onSelected: (m) => app.sendRemoteBroadcastCommand('overlay_mode', {'mode': m}),
            itemBuilder: (_) => [for (final (m, name) in modes) PopupMenuItem(value: m, child: Text(name))],
            child: const IgnorePointer(child: OutlinedButton(onPressed: null, child: Text('Overlay ▾'))),
          ),
        ),
      ]),
    );
  }

  // ----------------------------------------------------------------- hero
  Widget _scoreHero(BuildContext context, MatchSession s, InningsRecord rec) {
    final st = rec.state;
    final cs = context.cs;
    final target = st.setup.target;
    final ballsLeft = st.rules.maxBallsPerInnings - st.legalBalls;
    final need = target == null ? null : target - st.totalRuns;
    final rrr = (need != null && ballsLeft > 0) ? need * st.rules.ballsPerOver / ballsLeft : null;
    final app = context.read<AppController>();
    return AppCard(
      radius: 26,
      padding: const EdgeInsets.all(20),
      color: cs.surfaceContainerLow,
      borderColor: cs.outlineVariant,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          TeamLogoByName(name: rec.setup.battingTeam.name, code: rec.setup.battingTeam.code, size: 30),
          const SizedBox(width: 10),
          Expanded(child: Text('${rec.setup.battingTeam.name} batting', style: context.tt.titleSmall)),
          Pill(s.innings.length == 1 ? '1ST INNINGS' : '2ND INNINGS'),
          if (st.isFreeHit) ...[const SizedBox(width: 6), Pill('FREE HIT', color: context.hz.gold, filled: true)],
        ]),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${st.totalRuns}', style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w800, height: 1, letterSpacing: -2)),
          Text('/${st.wickets}', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant, height: 1.5)),
          const Spacer(),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${st.oversText} ov', style: context.tt.titleMedium),
            Text('of ${st.rules.oversPerInnings}', style: context.tt.bodySmall),
          ]),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 6, children: [
          if (s.innings.length == 1) Pill('CRR ${st.runRate.toStringAsFixed(2)}', color: cs.onSurfaceVariant),
          if (target != null) Pill('TARGET $target', color: cs.primary),
          if (need != null && need > 0) Pill('NEED $need FROM $ballsLeft', color: context.hz.gold),
          if (rrr != null && s.innings.length == 1) Pill('RRR ${rrr.toStringAsFixed(2)}', color: cs.onSurfaceVariant),
        ]),
      ]),
    );
  }

  Widget _crease(BuildContext context, InningsRecord rec, String Function(Team, int?) nm) {
    final st = rec.state;
    Widget row(int? id, bool onStrike) {
      if (id == null) return const SizedBox.shrink();
      final b = st.batterStats[id]!;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Icon(onStrike ? Icons.sports_cricket : Icons.circle_outlined, size: 16, color: onStrike ? context.cs.primary : context.cs.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(child: Text(nm(rec.setup.battingTeam, id), style: context.tt.titleSmall?.copyWith(fontWeight: onStrike ? FontWeight.w800 : FontWeight.w600), overflow: TextOverflow.ellipsis)),
          ...figureCells(context, ['${b.runs}', '${b.ballsFaced}', '${b.fours}', '${b.sixes}', b.strikeRate.toStringAsFixed(1)], strong: 0),
        ]),
      );
    }

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(children: [figureHeaderRow(context, 'Batters', const ['R', 'B', '4s', '6s', 'SR']), row(st.strikerId, true), if (st.strikerId != null && st.nonStrikerId != null) const Divider(height: 1), row(st.nonStrikerId, false)]),
    );
  }

  Widget _bowlerCard(BuildContext context, InningsRecord rec) {
    final st = rec.state;
    final b = st.bowlerStats[st.bowlerId]!;
    final name = rec.setup.bowlingTeam.playerById(st.bowlerId!)?.name ?? '?';
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(children: [
        figureHeaderRow(context, 'Bowler', const ['O', 'M', 'R', 'W', 'Eco']),
        Row(children: [
          Icon(Icons.sports_baseball_rounded, size: 18, color: context.cs.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(child: Text(name, style: context.tt.titleSmall, overflow: TextOverflow.ellipsis)),
          ...figureCells(context, [b.oversText(st.rules.ballsPerOver), '${b.maidens}', '${b.runsConceded}', '${b.wickets}', b.economy(st.rules.ballsPerOver).toStringAsFixed(1)], strong: 3),
        ]),
      ]),
    );
  }

  // ----------------------------------------------------------------- pad
  Widget _pad(BuildContext context, AppController app, InningsState st, InningsRecord rec) {
    final cs = context.cs;
    Widget runBtn(int r, {bool accent = false}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: SizedBox(
              height: 64,
              child: FilledButton(
                onPressed: () => _run(app, st, r),
                style: FilledButton.styleFrom(
                  backgroundColor: accent ? cs.primary.withOpacity(0.16) : cs.surfaceContainer,
                  foregroundColor: accent ? cs.primary : cs.onSurface,
                  side: BorderSide(color: accent ? cs.primary.withOpacity(0.6) : cs.outlineVariant),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
                child: Text('$r', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              ),
            ),
          ),
        );

    final modeHint = switch (_mode) {
      BallMode.normal => 'Runs off the bat',
      BallMode.wide => 'Wide - runs the batters ran',
      BallMode.noBall => 'No-ball - runs off the bat',
      BallMode.bye => 'Byes',
      BallMode.legBye => 'Leg-byes',
      BallMode.noBallBye => 'No-ball + byes',
      BallMode.noBallLegBye => 'No-ball + leg-byes',
    };

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 40,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final m in BallMode.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(label: Text(m.label), selected: _mode == m, showCheckmark: false, onSelected: (_) => setState(() => _mode = m)),
            ),
        ]),
      ),
      Padding(padding: const EdgeInsets.fromLTRB(4, 10, 4, 6), child: Text(modeHint.toUpperCase(), style: context.tt.labelSmall)),
      Row(children: [runBtn(0), runBtn(1), runBtn(2), runBtn(3)]),
      Row(children: [runBtn(4, accent: true), runBtn(5), runBtn(6, accent: true)]),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          flex: 3,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: SizedBox(
              height: 58,
              child: FilledButton.icon(
                onPressed: () => _wicketSheet(context, app, st, rec),
                icon: const Icon(Icons.close_rounded),
                label: const Text('WICKET', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1)),
                style: FilledButton.styleFrom(
                  backgroundColor: cs.error.withOpacity(0.16),
                  foregroundColor: cs.error,
                  side: BorderSide(color: cs.error.withOpacity(0.6)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          flex: 2,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: SizedBox(
              height: 58,
              child: OutlinedButton.icon(
                onPressed: () {
                  if (!app.undo()) showToast(context, app.message ?? 'Nothing to undo');
                },
                icon: const Icon(Icons.undo_rounded),
                label: const Text('Undo'),
                style: OutlinedButton.styleFrom(foregroundColor: cs.onSurface, side: BorderSide(color: cs.outline), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
              ),
            ),
          ),
        ),
      ]),
    ]);
  }

  Future<void> _wicketSheet(BuildContext context, AppController app, InningsState st, InningsRecord rec) async {
    final bowl = rec.setup.bowlingTeam, bat = rec.setup.battingTeam;
    DismissalType? sel;
    int? outId = st.strikerId, fielder, runs = 0;
    final result = await showModalBottomSheet<Delivery>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        // As tall as its content (not a tall draggable sheet), so the wicket types sit at the
        // bottom of the screen, within reach of the thumb. It scrolls only if it gets very tall.
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.9),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('How was the batter out?', style: c.tt.titleLarge),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final t in DismissalType.values)
                ChoiceChip(
                  label: Text(t.label),
                  selected: sel == t,
                  showCheckmark: false,
                  onSelected: (_) {
                    if (!t.needsDetails) {
                      Navigator.pop(c, buildDelivery(_mode, 0, wicket: t, strikerId: st.strikerId!));
                    } else {
                      set(() {
                        sel = t;
                        fielder = null;
                        runs = 0;
                        outId = st.strikerId;
                      });
                    }
                  },
                ),
            ]),
            if (sel != null) ...[
              if (sel!.canInvolveNonStriker) ...[
                const SizedBox(height: 18),
                Text('WHO IS OUT', style: c.tt.labelSmall),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  for (final id in [st.strikerId, st.nonStrikerId].whereType<int>())
                    ChoiceChip(label: Text(bat.playerById(id)?.name ?? '?'), selected: outId == id, showCheckmark: false, onSelected: (_) => set(() => outId = id)),
                ]),
                const SizedBox(height: 14),
                Text('RUNS COMPLETED', style: c.tt.labelSmall),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  for (final r in [0, 1, 2, 3]) ChoiceChip(label: Text('$r'), selected: runs == r, showCheckmark: false, onSelected: (_) => set(() => runs = r)),
                ]),
              ],
              if (sel!.takesFielder) ...[
                const SizedBox(height: 14),
                Text(sel == DismissalType.caught ? 'CAUGHT BY' : (sel == DismissalType.stumped ? 'STUMPED BY' : 'FIELDER (OPTIONAL)'), style: c.tt.labelSmall),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final p in bowl.players)
                    ChoiceChip(label: Text(p.name), selected: fielder == p.id, showCheckmark: false, onSelected: (_) => set(() => fielder = fielder == p.id ? null : p.id)),
                ]),
              ],
              const SizedBox(height: 22),
              PrimaryButton(
                label: 'Confirm ${sel!.label.toLowerCase()}',
                onPressed: () => Navigator.pop(c, buildDelivery(_mode, runs ?? 0, wicket: sel, outBatterId: outId, strikerId: st.strikerId!, fielderId: fielder)),
              ),
            ],
              ]),
            ),
          ),
        );
      }),
    );
    if (result == null || !context.mounted) return;
    if (app.score(result)) {
      setState(() => _mode = BallMode.normal);
    } else {
      showToast(context, app.message ?? 'Not allowed');
    }
  }

  // ----------------------------------------------------------------- pickers & cards
  Widget _picker(BuildContext context, String title, String sub, List<Player> players, bool Function(Player) onPick, {String? Function(Player)? subtitle}) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      borderColor: context.cs.primary.withOpacity(0.4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Pill(title.toUpperCase()),
        const SizedBox(height: 8),
        Text(sub, style: context.tt.titleMedium),
        const SizedBox(height: 12),
        if (players.isEmpty) Text('No one is available. Add a player from the menu.', style: context.tt.bodySmall),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in players)
            ActionChip(
              label: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(p.name),
                if (subtitle?.call(p) != null) Text(subtitle!(p)!, style: context.tt.labelSmall),
              ]),
              onPressed: () {
                if (!onPick(p)) showToast(context, context.read<AppController>().message ?? 'Not allowed');
              },
            ),
        ]),
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: () {
            final app = context.read<AppController>();
            if (!app.undo()) showToast(context, app.message ?? 'Nothing to undo');
          },
          icon: const Icon(Icons.undo_rounded, size: 18),
          label: const Text('Undo last ball'),
        ),
      ]),
    );
  }

  Widget _otherPhoneCard(BuildContext context, AppController app) {
    return AppCard(
      padding: const EdgeInsets.all(20),
      borderColor: context.cs.primary.withOpacity(0.4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Pill('OTHER PHONE SCORING', dot: true),
        const SizedBox(height: 10),
        Text('${app.secondScorerName == null ? 'Your second scorer' : '@${app.secondScorerName}'} is scoring this match.', style: context.tt.titleMedium),
        const SizedBox(height: 4),
        Text('The score on this screen updates live. Take back scoring to continue from here.', style: context.tt.bodySmall),
        const SizedBox(height: 16),
        PrimaryButton(label: 'Take back scoring', icon: Icons.pan_tool_alt_rounded, onPressed: app.takeBackScoring),
      ]),
    );
  }

  Future<void> _secondScorerSheet(BuildContext context) async {
    final ctrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Consumer<AppController>(
        builder: (c, app, _) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.of(c).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Second scorer', style: c.tt.titleLarge),
            const SizedBox(height: 6),
            Text('Let another account score this match from their phone. Turn on sharing in Account first.', style: c.tt.bodySmall),
            const SizedBox(height: 14),
            if (app.secondScorerName != null) ...[
              AppCard(child: Row(children: [
                Icon(Icons.person_rounded, color: c.cs.primary),
                const SizedBox(width: 10),
                Expanded(child: Text('@${app.secondScorerName}', style: c.tt.titleSmall)),
                TextButton(onPressed: app.removeSecondScorer, child: const Text('Remove')),
              ])),
            ] else ...[
              TextField(controller: ctrl, autocorrect: false, decoration: const InputDecoration(labelText: "Their username", prefixText: '@')),
              const SizedBox(height: 12),
              PrimaryButton(label: 'Add scorer', onPressed: () => app.addSecondScorer(ctrl.text)),
            ],
            if (app.secondScorerMessage != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(app.secondScorerMessage!, style: TextStyle(color: c.cs.error))),
          ]),
        ),
      ),
    );
  }

  Widget _motm(BuildContext context, MatchAward a) => AppCard(
        color: context.hz.gold.withOpacity(0.12),
        borderColor: context.hz.gold.withOpacity(0.5),
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Icon(Icons.military_tech_rounded, color: context.hz.gold, size: 30),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('MAN OF THE MATCH', style: context.tt.labelSmall),
            Text(a.playerName, style: context.tt.titleMedium),
            Text('${a.teamName} · ${a.summary}', style: context.tt.bodySmall),
          ])),
        ]),
      );

  Widget _breakCard(BuildContext context, MatchSession s) {
    final first = s.innings[0].state;
    return AppCard(
      padding: const EdgeInsets.all(20),
      borderColor: context.cs.primary.withOpacity(0.4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Pill('INNINGS BREAK'),
        const SizedBox(height: 10),
        Text('${s.innings[0].setup.battingTeam.name} scored ${first.totalRuns}/${first.wickets}', style: context.tt.titleLarge),
        const SizedBox(height: 4),
        Text('${s.setup.secondBattingTeam.name} need ${first.totalRuns + 1} to win.', style: context.tt.bodyMedium),
        const SizedBox(height: 18),
        PrimaryButton(
          label: 'Start second innings',
          icon: Icons.play_arrow_rounded,
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LineupScreen(secondInnings: true))),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () {
            final app = context.read<AppController>();
            if (!app.undo()) showToast(context, app.message ?? 'Nothing to undo');
          },
          icon: const Icon(Icons.undo_rounded, size: 18),
          label: const Text('Undo last ball'),
        ),
      ]),
    );
  }

  Widget _resultCard(BuildContext context, MatchSession s) {
    return AppCard(
      padding: const EdgeInsets.all(22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Pill('MATCH COMPLETE'),
        const SizedBox(height: 12),
        Text(s.resultText() ?? 'Match complete', style: context.tt.headlineSmall),
        if (ManOfTheMatch.compute(s) != null) ...[
          const SizedBox(height: 14),
          _motm(context, ManOfTheMatch.compute(s)!),
        ],
        const SizedBox(height: 18),
        PrimaryButton(label: 'View scorecard', icon: Icons.table_chart_rounded, onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MatchMoreScreen()))),
        const SizedBox(height: 8),
        GhostButton(label: 'Share result', icon: Icons.ios_share_rounded, onPressed: () => shareMatchCard(context, s)),
        const SizedBox(height: 8),
        GhostButton(label: 'Share scorecard as PDF', icon: Icons.picture_as_pdf_rounded, onPressed: () => shareMatchPdf(context, s)),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () {
            final app = context.read<AppController>();
            if (!app.undo()) showToast(context, app.message ?? 'Nothing to undo');
          },
          icon: const Icon(Icons.undo_rounded, size: 18),
          label: const Text('Undo last ball'),
        ),
      ]),
    );
  }
}
