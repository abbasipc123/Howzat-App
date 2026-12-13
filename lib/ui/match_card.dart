import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../data/stores.dart';
import '../domain/scoring.dart';
import '../domain/session.dart';
import '../state/app_controller.dart';

class MatchCard extends StatelessWidget {
  const MatchCard({super.key, required this.match, required this.onTap, this.onLongPress, this.compact = false});
  final SavedMatch match;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = match.session;
    final app = context.read<AppController>();
    final live = s.status != MatchStatus.complete;
    final summary = s.setup.details.summary;

    Widget row(InningsRecord rec) {
      final st = rec.state;
      final team = rec.setup.battingTeam;
      final batting = live && identical(rec, s.currentInnings) && s.status != MatchStatus.inningsBreak;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          TeamAvatar(name: team.name, size: 34, logo: _logoFor(app, s, team.id)),
          const SizedBox(width: 12),
          Expanded(child: Text(team.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.titleSmall)),
          Text('${st.totalRuns}/${st.wickets}', style: context.tt.titleMedium?.copyWith(color: batting ? context.cs.primary : null)),
          const SizedBox(width: 6),
          SizedBox(width: 52, child: Text('(${st.oversText})', textAlign: TextAlign.right, style: context.tt.bodySmall)),
        ]),
      );
    }

    final pending = s.innings.length < 2
        ? [Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: [
              TeamAvatar(name: s.setup.secondBattingTeam.name, size: 34, logo: _logoFor(app, s, s.setup.secondBattingTeam.id)),
              const SizedBox(width: 12),
              Expanded(child: Text(s.setup.secondBattingTeam.name, style: context.tt.titleSmall)),
              Text('Yet to bat', style: context.tt.bodySmall),
            ]),
          )]
        : <Widget>[];

    return AppCard(
      onTap: onTap,
      onLongPress: onLongPress,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (live) const Pill('LIVE', dot: true, color: Color(0xFFFF5C6A)) else const Pill('RESULT'),
          const Spacer(),
          if (summary != null && !compact)
            Flexible(child: Text(summary, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.tt.bodySmall)),
        ]),
        const SizedBox(height: 8),
        ...s.innings.map(row),
        ...pending,
        const SizedBox(height: 8),
        Text(
          s.resultText() ?? (s.status == MatchStatus.inningsBreak ? 'Innings break · target ${s.innings[0].state.totalRuns + 1}' : _chase(s)),
          style: context.tt.labelLarge?.copyWith(color: s.result != null ? context.cs.primary : context.cs.onSurfaceVariant),
        ),
      ]),
    );
  }

  static String _chase(MatchSession s) {
    final st = s.currentState;
    final t = st.setup.target;
    if (t == null) return 'First innings in progress';
    final need = t - st.totalRuns;
    final left = st.rules.maxBallsPerInnings - st.legalBalls;
    return 'Need $need from $left balls';
  }

  static File? _logoFor(AppController app, MatchSession s, int matchTeamId) {
    final name = (s.setup.teamA.id == matchTeamId ? s.setup.teamA : s.setup.teamB).name;
    final saved = app.teams.where((t) => t.name == name).firstOrNull;
    return saved == null ? null : app.images.teamLogo(saved.id);
  }
}
