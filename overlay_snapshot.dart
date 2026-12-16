import '../domain/models.dart';
import '../domain/scoring.dart';
import '../domain/session.dart';

/// Everything the score graphics need, copied out of a match at one moment.
/// A line-for-line port of OverlaySnapshot.from in the original app; the map is read back by
/// OverlaySnapshot.fromMap on the Android side.
Map<String, Object?> buildOverlaySnapshot(MatchSession session) {
  final innings = session.currentInnings;
  final state = innings.state;
  final setup = innings.setup;
  final rules = setup.rules;
  final bpo = rules.ballsPerOver;

  Map<String, Object?>? batter(int? id, bool onStrike, {bool previous = false}) {
    if (id == null) return null;
    final stats = state.batterStats[id];
    return {
      'name': setup.battingTeam.playerById(id)?.name ?? 'Batter',
      'runs': stats?.runs ?? 0,
      'balls': stats?.ballsFaced ?? 0,
      'onStrike': onStrike,
      'previous': previous,
    };
  }

  Map<String, Object?> bowlerLine(int id, {bool previous = false}) {
    final stats = state.bowlerStats[id];
    return {
      'name': setup.bowlingTeam.playerById(id)?.name ?? 'Bowler',
      'overs': stats?.oversText(bpo) ?? '0.0',
      'maidens': stats?.maidens ?? 0,
      'runs': stats?.runsConceded ?? 0,
      'wickets': stats?.wickets ?? 0,
      'previous': previous,
    };
  }

  final bowlerId = state.bowlerId;
  // Between overs there is no bowler yet: keep showing the last one (blurred) until the next is chosen.
  final previousBowler = bowlerId == null && !state.isComplete && state.lastOverBowlerId != null
      ? bowlerLine(state.lastOverBowlerId!, previous: true)
      : null;
  // After a wicket one batting slot is empty until the next batter comes in: show the one who got out.
  final outId = state.fallOfWickets.isEmpty ? null : state.fallOfWickets.last.batterOutId;
  final strikerSlotEmpty = state.strikerId == null;
  final previousBatter = state.needsNewBatter && outId != null && strikerSlotEmpty != (state.nonStrikerId == null)
      ? batter(outId, false, previous: true)
      : null;

  final target = setup.target;
  final ballsLeft = rules.maxBallsPerInnings - state.legalBalls;
  String? chase;
  if (target != null && !state.isComplete) {
    final need = target - state.totalRuns;
    if (need > 0 && target > 0 && need / target <= 0.20) {
      chase = 'Need $need from $ballsLeft ${ballsLeft == 1 ? 'ball' : 'balls'}';
    }
  }
  final needRuns = target != null && !state.isComplete ? target - state.totalRuns : 0;
  final requireFrom = needRuns > 0
      ? (ballsLeft >= bpo ? 'from ${ballsLeft ~/ bpo}.${ballsLeft % bpo} overs' : 'from $ballsLeft ${ballsLeft == 1 ? 'ball' : 'balls'}')
      : null;
  final runRate = state.legalBalls > 0 ? (state.totalRuns * bpo / state.legalBalls).toStringAsFixed(2) : '0.00';

  final currentCard = _card(innings);
  final allCards = [for (final record in session.innings) _card(record)];

  return {
    'battingTeam': setup.battingTeam.name,
    'bowlingTeam': setup.bowlingTeam.name,
    'inningsNumber': session.innings.length,
    'runs': state.totalRuns,
    'wickets': state.wickets,
    'overs': state.oversText,
    'oversLimit': rules.oversPerInnings,
    'striker': batter(state.strikerId, true),
    'nonStriker': batter(state.nonStrikerId, false),
    'bowler': bowlerId == null ? null : bowlerLine(bowlerId),
    'target': target,
    'chaseText': chase,
    'isFreeHit': state.isFreeHit,
    'resultText': session.resultText(),
    'thisOver': _currentOver(innings.events, bpo),
    'scorecardLines': _scorecardLines(session),
    'inningsSummary': _inningsSummary(session),
    'battingCard': currentCard,
    'bowlingCard': currentCard,
    'summaryCards': allCards,
    'requireRuns': needRuns > 0 ? 'Require $needRuns' : null,
    'requireFrom': requireFrom,
    'runRateText': runRate,
    'previousBatter': previousBatter,
    'previousBatterWasStriker': strikerSlotEmpty,
    'previousBowler': previousBowler,
  };
}

List<String> _currentOver(List<ScoringEvent> events, int ballsPerOver) {
  final all = [for (final e in events) if (e is BallBowled) e.delivery];
  final result = <String>[];
  // Legal balls already bowled in the over in progress: 0 at the start of an over.
  final inCurrentOver = all.where((d) => d.extra.isLegalBall).length % ballsPerOver;
  var legal = 0;
  for (final d in all.reversed) {
    if (d.extra.isLegalBall && legal >= inCurrentOver) break;
    final String label;
    if (d.wicket != null) {
      label = 'W';
    } else if (d.extra == ExtraType.wide) {
      label = d.extraRuns > 0 ? 'Wd+${d.extraRuns}' : 'Wd';
    } else if (d.extra.isNoBall) {
      final runs = d.runsOffBat + d.extraRuns;
      label = runs > 0 ? 'Nb+$runs' : 'Nb';
    } else if (d.extra == ExtraType.bye) {
      label = 'B${d.extraRuns}';
    } else if (d.extra == ExtraType.legBye) {
      label = 'Lb${d.extraRuns}';
    } else if (d.isBoundary && d.runsOffBat == 4) {
      label = '4';
    } else if (d.isBoundary && d.runsOffBat == 6) {
      label = '6';
    } else if (d.runsOffBat == 0) {
      label = '•';
    } else {
      label = '${d.runsOffBat}';
    }
    result.add(label);
    if (d.extra.isLegalBall) legal++;
  }
  return result.reversed.toList();
}

String _strikeRate(int runs, int balls) => balls <= 0 ? '-' : (runs * 100 / balls).toStringAsFixed(1);

String _dismissal(BatterStats stats, Team bowling) {
  final wicket = stats.dismissal;
  if (wicket == null) return 'not out';
  String name(int id) => bowling.playerById(id)?.name ?? '?';
  final bowler = stats.dismissedByBowlerId == null ? '?' : name(stats.dismissedByBowlerId!);
  final fielder = wicket.fielderId == null ? null : name(wicket.fielderId!);
  return switch (wicket.type) {
    DismissalType.bowled => 'b $bowler',
    DismissalType.caught => fielder != null ? 'c $fielder b $bowler' : 'caught b $bowler',
    DismissalType.lbw => 'lbw b $bowler',
    DismissalType.stumped => fielder != null ? 'st $fielder b $bowler' : 'stumped b $bowler',
    DismissalType.hitWicket => 'hit wicket b $bowler',
    DismissalType.runOut => fielder != null ? 'run out ($fielder)' : 'run out',
    DismissalType.obstructingTheField => 'obstructing the field',
    DismissalType.hitBallTwice => 'hit the ball twice',
  };
}

Map<String, Object?> _card(InningsRecord record) {
  final rs = record.state;
  final batTeam = record.setup.battingTeam;
  final bowlTeam = record.setup.bowlingTeam;
  final bpo = record.setup.rules.ballsPerOver;
  return {
    'team': batTeam.name,
    'runs': rs.totalRuns,
    'wickets': rs.wickets,
    'overs': rs.oversText,
    'extras': rs.extras.total,
    'batting': [
      for (final bs in rs.batterStats.values)
        {
          'name': batTeam.playerById(bs.playerId)?.name ?? 'Batter',
          'dismissal': _dismissal(bs, bowlTeam),
          'runs': bs.runs,
          'balls': bs.ballsFaced,
          'fours': bs.fours,
          'sixes': bs.sixes,
          'notOut': bs.dismissal == null,
          'strikeRate': _strikeRate(bs.runs, bs.ballsFaced),
        },
    ],
    'bowling': [
      for (final bs in rs.bowlerStats.values)
        {
          'name': bowlTeam.playerById(bs.playerId)?.name ?? 'Bowler',
          'overs': bs.oversText(bpo),
          'maidens': bs.maidens,
          'runs': bs.runsConceded,
          'wickets': bs.wickets,
          'economy': bs.legalBalls > 0 ? (bs.runsConceded * bpo / bs.legalBalls).toStringAsFixed(2) : '0.00',
        },
    ],
    'yetToBat': [for (final id in rs.unusedBatterIds) if (batTeam.playerById(id) != null) batTeam.playerById(id)!.name],
    'fallOfWickets': [for (final f in rs.fallOfWickets) f.teamRuns],
  };
}

List<String> _scorecardLines(MatchSession session) {
  final lines = <String>[];
  for (var i = 0; i < session.innings.length; i++) {
    final record = session.innings[i];
    final rs = record.state;
    final batTeam = record.setup.battingTeam;
    final bowlTeam = record.setup.bowlingTeam;
    lines.add('INNINGS ${i + 1}: ${batTeam.name}  ${rs.totalRuns}/${rs.wickets} (${rs.oversText} ov)');
    lines.add('BATTING  Batter · Dismissal · R (B) · 4s · 6s · SR');
    for (final b in rs.batterStats.values) {
      final name = batTeam.playerById(b.playerId)?.name ?? 'Batter';
      lines.add('$name · ${_dismissal(b, bowlTeam)} · ${b.runs} (${b.ballsFaced}) · ${b.fours} · ${b.sixes} · ${_strikeRate(b.runs, b.ballsFaced)}');
    }
    if (rs.unusedBatterIds.isNotEmpty) {
      lines.add('Yet to bat: ${rs.unusedBatterIds.map((id) => batTeam.playerById(id)?.name ?? '?').join(', ')}');
    }
    lines.add('Extras: ${rs.extras.total} (Wd ${rs.extras.wides}, Nb ${rs.extras.noBalls}, B ${rs.extras.byes}, Lb ${rs.extras.legByes})');
    lines.add('BOWLING  Bowler · O-M-R-W');
    for (final b in rs.bowlerStats.values) {
      final name = bowlTeam.playerById(b.playerId)?.name ?? 'Bowler';
      lines.add('$name · ${b.oversText(record.setup.rules.ballsPerOver)}-${b.maidens}-${b.runsConceded}-${b.wickets}');
    }
    if (rs.fallOfWickets.isNotEmpty) {
      lines.add('Fall of wickets: ${rs.fallOfWickets.map((f) => '${f.wicketNumber}-${f.teamRuns}').join(', ')}');
    }
  }
  final result = session.resultText();
  if (result != null) lines.add(result);
  return lines;
}

List<String> _inningsSummary(MatchSession session) {
  final record = session.currentInnings;
  final state = record.state;
  final setup = record.setup;
  final batters = state.batterStats.values;
  final lines = <String>[
    '${setup.battingTeam.name}  ${state.totalRuns}/${state.wickets}  (${state.oversText} overs)',
    'Extras ${state.extras.total}  ·  ${batters.fold<int>(0, (a, b) => a + b.fours)} fours  ·  ${batters.fold<int>(0, (a, b) => a + b.sixes)} sixes',
  ];
  if (batters.isNotEmpty) {
    final top = batters.reduce((a, b) => b.runs > a.runs ? b : a);
    lines.add('Top batter: ${setup.battingTeam.playerById(top.playerId)?.name ?? 'Batter'}  ${top.runs} (${top.ballsFaced})');
  }
  if (state.bowlerStats.isNotEmpty) {
    int worth(BowlerStats s) => s.wickets * 100 - s.runsConceded;
    final best = state.bowlerStats.values.reduce((a, b) => worth(b) > worth(a) ? b : a);
    lines.add('Best bowling: ${setup.bowlingTeam.playerById(best.playerId)?.name ?? 'Bowler'}  '
        '${best.oversText(setup.rules.ballsPerOver)}-${best.maidens}-${best.runsConceded}-${best.wickets}');
  }
  lines.add(session.status == MatchStatus.complete
      ? session.resultText() ?? 'Match complete'
      : (state.isComplete ? 'Innings complete' : '${setup.battingTeam.name} innings'));
  return lines;
}
