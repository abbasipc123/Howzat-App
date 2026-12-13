import 'dart:math' as math;
import 'models.dart';
import 'scoring.dart';
import 'session.dart';

class MatchAward {
  const MatchAward({required this.playerId, required this.playerName, required this.teamId, required this.teamName, required this.points, this.battingLine, this.bowlingLine, this.fieldingLine});
  final int playerId, teamId;
  final String playerName, teamName;
  final double points;
  final String? battingLine, bowlingLine, fieldingLine;
  String get summary => [battingLine, bowlingLine, fieldingLine].whereType<String>().join(' · ');
}

class _Acc {
  _Acc(this.playerId, this.name, this.teamId, this.teamName);
  final int playerId, teamId;
  final String name, teamName;
  int runs = 0, balls = 0, fours = 0, sixes = 0, wickets = 0, runsConceded = 0, legalBalls = 0, maidens = 0, catches = 0, stumpings = 0, runOuts = 0;
  bool batted = false, out = false, bowled = false;
  double battingPoints = 0, bowlingPoints = 0;
}

/// Port of ManOfTheMatch.kt - same points, same 10% winner boost.
class ManOfTheMatch {
  static MatchAward? compute(MatchSession s) {
    final r = ranking(s);
    return r.isEmpty ? null : r.first;
  }

  static double _battingPoints(BatterStats b) {
    var pts = b.runs + b.fours * 1.0 + b.sixes * 2.0;
    if (b.runs >= 25) pts += 5;
    if (b.runs >= 50) pts += 10;
    if (b.runs >= 100) pts += 25;
    return pts;
  }

  static double _bowlingPoints(BowlerStats b, double runsPerBall) {
    var pts = b.wickets * 25.0 + b.maidens * 8.0;
    if (b.wickets >= 3) pts += 10;
    if (b.wickets >= 5) pts += 20;
    if (b.legalBalls > 0) {
      final saved = runsPerBall * b.legalBalls - b.runsConceded;
      pts += (saved * 0.5).clamp(-10.0, 20.0);
    }
    return pts;
  }

  static String? _fieldingLine(int c, int s, int r) {
    final parts = <String>[
      if (c > 0) '$c ${c == 1 ? 'catch' : 'catches'}',
      if (s > 0) '$s ${s == 1 ? 'stumping' : 'stumpings'}',
      if (r > 0) '$r ${r == 1 ? 'run out' : 'run outs'}',
    ];
    return parts.isEmpty ? null : parts.join(', ');
  }

  static List<MatchAward> ranking(MatchSession session) {
    if (session.status != MatchStatus.complete) return [];
    final acc = <int, _Acc>{};
    for (final team in [session.setup.teamA, session.setup.teamB]) {
      for (final p in team.players) {
        acc[p.id] = _Acc(p.id, p.name, team.id, team.name);
      }
    }
    final totalRuns = session.innings.fold(0, (a, i) => a + i.state.totalRuns);
    final totalBalls = session.innings.fold(0, (a, i) => a + i.state.legalBalls);
    final runsPerBall = totalBalls > 0 ? totalRuns / totalBalls : 0.0;

    for (final rec in session.innings) {
      final st = rec.state;
      st.batterStats.forEach((id, b) {
        final a = acc[id];
        if (a == null) return;
        a.batted = true;
        a.runs += b.runs;
        a.balls += b.ballsFaced;
        a.fours += b.fours;
        a.sixes += b.sixes;
        if (b.isOut) a.out = true;
        a.battingPoints += _battingPoints(b);
      });
      st.bowlerStats.forEach((id, b) {
        final a = acc[id];
        if (a == null) return;
        a.bowled = true;
        a.wickets += b.wickets;
        a.runsConceded += b.runsConceded;
        a.legalBalls += b.legalBalls;
        a.maidens += b.maidens;
        a.bowlingPoints += _bowlingPoints(b, runsPerBall);
      });
      for (final e in rec.events) {
        if (e is! BallBowled) continue;
        final w = e.delivery.wicket;
        final f = w?.fielderId == null ? null : acc[w!.fielderId];
        if (w == null || f == null) continue;
        switch (w.type) {
          case DismissalType.caught:
            f.catches++;
          case DismissalType.stumped:
            f.stumpings++;
          case DismissalType.runOut:
            f.runOuts++;
          default:
            break;
        }
      }
    }

    final r = session.result;
    final int? winner = switch (r) {
      WonByRuns(:final winnerTeamId) => winnerTeamId,
      WonByWickets(:final winnerTeamId) => winnerTeamId,
      _ => null,
    };
    final bpo = session.setup.rules.ballsPerOver;
    final scored = <(_Acc, double)>[];
    for (final a in acc.values) {
      final fielding = a.catches * 10.0 + a.stumpings * 15.0 + a.runOuts * 12.0;
      var total = a.battingPoints + a.bowlingPoints + fielding;
      if (total > 0 && a.teamId == winner) total *= 1.10;
      if (total > 0) scored.add((a, total));
    }
    scored.sort((x, y) => y.$2 != x.$2 ? y.$2.compareTo(x.$2) : x.$1.name.toLowerCase().compareTo(y.$1.name.toLowerCase()));
    return [
      for (final (a, total) in scored)
        MatchAward(
          playerId: a.playerId, playerName: a.name, teamId: a.teamId, teamName: a.teamName, points: total,
          battingLine: (a.batted && (a.balls > 0 || a.runs > 0)) ? '${a.runs}${a.out ? '' : '*'} (${a.balls})' : null,
          bowlingLine: (a.bowled && a.legalBalls > 0) ? '${a.wickets}/${a.runsConceded} (${a.legalBalls ~/ bpo}.${a.legalBalls % bpo})' : null,
          fieldingLine: _fieldingLine(a.catches, a.stumpings, a.runOuts),
        ),
    ];
  }
}

class WormPoint {
  const WormPoint(this.balls, this.runs);
  final int balls, runs;
}

class OverSummary {
  const OverSummary(this.over, this.runs, this.wickets);
  final int over, runs, wickets;
}

class PartnershipDetail {
  const PartnershipDetail({this.wicketNumber, required this.batterAId, required this.batterBId, required this.batterARuns, required this.batterABalls, required this.batterBRuns, required this.batterBBalls, required this.runs, required this.balls});
  final int? wicketNumber;
  final int batterAId, batterBId, batterARuns, batterABalls, batterBRuns, batterBBalls, runs, balls;
}

class MatchInsights {
  static List<WormPoint> wormPoints(InningsRecord rec) {
    final bpo = rec.setup.rules.ballsPerOver;
    final points = <WormPoint>[const WormPoint(0, 0)];
    var state = ScoringEngine.startInnings(rec.setup);
    for (final e in rec.events) {
      final r = ScoringEngine.apply(state, e);
      if (r is! Applied) continue;
      state = r.state;
      if (e is BallBowled && state.legalBalls > 0 && state.legalBalls % bpo == 0) {
        final p = WormPoint(state.legalBalls, state.totalRuns);
        if (points.last.balls == p.balls) {
          points[points.length - 1] = p;
        } else {
          points.add(p);
        }
      }
    }
    final now = WormPoint(state.legalBalls, state.totalRuns);
    if (points.last.balls == now.balls) {
      points[points.length - 1] = now;
    } else {
      points.add(now);
    }
    return points;
  }

  static List<OverSummary> overSummaries(InningsRecord rec) {
    final bpo = rec.setup.rules.ballsPerOver;
    final runs = <int, int>{}, wickets = <int, int>{};
    var state = ScoringEngine.startInnings(rec.setup);
    for (final e in rec.events) {
      final r = ScoringEngine.apply(state, e);
      if (r is! Applied) continue;
      if (e is BallBowled) {
        final over = state.legalBalls ~/ bpo + 1;
        runs[over] = (runs[over] ?? 0) + (r.state.totalRuns - state.totalRuns);
        wickets[over] = (wickets[over] ?? 0) + (r.state.wickets - state.wickets);
      }
      state = r.state;
    }
    final keys = runs.keys.toList()..sort();
    return [for (final k in keys) OverSummary(k, runs[k]!, wickets[k] ?? 0)];
  }

  static List<PartnershipDetail> partnershipDetails(InningsRecord rec) {
    final result = <PartnershipDetail>[];
    var state = ScoringEngine.startInnings(rec.setup);
    var startRuns = 0, startBalls = 0;
    var startStats = state.batterStats;

    PartnershipDetail build(int a, int b, InningsState end, int? wk) => PartnershipDetail(
          wicketNumber: wk, batterAId: a, batterBId: b,
          batterARuns: (end.batterStats[a]?.runs ?? 0) - (startStats[a]?.runs ?? 0),
          batterABalls: (end.batterStats[a]?.ballsFaced ?? 0) - (startStats[a]?.ballsFaced ?? 0),
          batterBRuns: (end.batterStats[b]?.runs ?? 0) - (startStats[b]?.runs ?? 0),
          batterBBalls: (end.batterStats[b]?.ballsFaced ?? 0) - (startStats[b]?.ballsFaced ?? 0),
          runs: end.totalRuns - startRuns, balls: end.legalBalls - startBalls,
        );

    for (final e in rec.events) {
      final applied = ScoringEngine.apply(state, e);
      if (applied is! Applied) continue;
      final next = applied.state;
      if (next.wickets > state.wickets) {
        final a = state.strikerId, b = state.nonStrikerId;
        if (a != null && b != null) result.add(build(a, b, next, next.wickets));
        startRuns = next.totalRuns;
        startBalls = next.legalBalls;
        startStats = next.batterStats;
      }
      state = next;
    }
    final a = state.strikerId, b = state.nonStrikerId;
    if (a != null && b != null && (state.totalRuns > startRuns || state.legalBalls > startBalls)) result.add(build(a, b, state, null));
    return result;
  }

  static double? requiredRunRate(MatchSession s) {
    final target = s.target;
    if (target == null || s.status != MatchStatus.secondInnings) return null;
    final st = s.currentState;
    final left = st.rules.maxBallsPerInnings - st.legalBalls;
    if (left <= 0) return null;
    final need = math.max(0, target - st.totalRuns);
    return need * st.rules.ballsPerOver / left;
  }
}
