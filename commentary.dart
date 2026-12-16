import 'models.dart';
import 'scoring.dart';
import 'session.dart';

/// One delivery in the commentary, with the names of who bowled and who faced it.
class CommentaryBall {
  const CommentaryBall(this.overBall, this.delivery, this.bowlerName, this.batterName);

  /// "over.ball", for example "3.4".
  final String overBall;
  final Delivery delivery;
  final String bowlerName;
  final String batterName;
}

/// One over (or the over in progress) with the score at its end.
class CommentaryOver {
  const CommentaryOver({required this.number, required this.balls, required this.runs, required this.wickets, required this.scoreRuns, required this.scoreWickets});
  final int number;
  final List<CommentaryBall> balls;
  final int runs;
  final int wickets;
  final int scoreRuns;
  final int scoreWickets;
}

/// Port of InningsCommentary's grouping in Premium.kt.
class Commentary {
  static int _runsOf(Delivery d, MatchRules rules) {
    final penalty = switch (d.extra) {
      ExtraType.wide => rules.widePenaltyRuns,
      ExtraType.noBall || ExtraType.noBallBye || ExtraType.noBallLegBye => rules.noBallPenaltyRuns,
      _ => 0,
    };
    return d.runsOffBat + d.extraRuns + penalty;
  }

  /// Overs in bowling order (oldest first). Callers reverse them to show newest on top.
  static List<CommentaryOver> overs(InningsRecord rec) {
    final bpo = rec.setup.rules.ballsPerOver < 1 ? 1 : rec.setup.rules.ballsPerOver;
    final rules = rec.setup.rules;

    final details = <CommentaryBall>[];
    var legal = 0;
    var state = ScoringEngine.startInnings(rec.setup);
    for (final e in rec.events) {
      final r = ScoringEngine.apply(state, e);
      if (r is! Applied) continue;
      if (e is BallBowled) {
        final overNumber = legal ~/ bpo;
        final ballNumber = legal % bpo + 1;
        final bowler = state.bowlerId == null ? null : rec.setup.bowlingTeam.playerById(state.bowlerId!)?.name;
        final batter = state.strikerId == null ? null : rec.setup.battingTeam.playerById(state.strikerId!)?.name;
        details.add(CommentaryBall('$overNumber.$ballNumber', e.delivery, bowler ?? 'Bowler', batter ?? 'Batter'));
        if (e.delivery.extra.isLegalBall) legal++;
      }
      state = r.state;
    }

    final result = <CommentaryOver>[];
    var legalBalls = 0;
    var current = <CommentaryBall>[];
    var runningRuns = 0;
    var runningWickets = 0;
    CommentaryOver close(int number) {
      final runs = current.fold<int>(0, (a, b) => a + _runsOf(b.delivery, rules));
      final wkts = current.where((b) => b.delivery.wicket != null).length;
      return CommentaryOver(number: number, balls: List.unmodifiable(current), runs: runs, wickets: wkts, scoreRuns: runningRuns, scoreWickets: runningWickets);
    }

    for (final b in details) {
      current.add(b);
      runningRuns += _runsOf(b.delivery, rules);
      if (b.delivery.wicket != null) runningWickets++;
      if (b.delivery.extra.isLegalBall) legalBalls++;
      if (b.delivery.extra.isLegalBall && legalBalls % bpo == 0) {
        result.add(close(legalBalls ~/ bpo));
        current = <CommentaryBall>[];
      }
    }
    if (current.isNotEmpty) result.add(close(legalBalls ~/ bpo + 1));
    return result;
  }
}

/// Port of BallText.describe from the Kotlin app.
String describeBallText(Delivery d) {
  String runs(int n) => n == 1 ? '1 run' : '$n runs';
  final base = switch (d.extra) {
    ExtraType.wide => 'Wide${d.extraRuns > 0 ? ' +${d.extraRuns}' : ''}',
    ExtraType.noBall => d.runsOffBat > 0 ? 'No-ball, ${runs(d.runsOffBat)} off the bat' : 'No-ball',
    ExtraType.noBallBye => 'No-ball + ${d.extraRuns == 1 ? '1 bye' : '${d.extraRuns} byes'}',
    ExtraType.noBallLegBye => 'No-ball + ${d.extraRuns == 1 ? '1 leg-bye' : '${d.extraRuns} leg-byes'}',
    ExtraType.bye => d.extraRuns == 1 ? '1 bye' : '${d.extraRuns} byes',
    ExtraType.legBye => d.extraRuns == 1 ? '1 leg-bye' : '${d.extraRuns} leg-byes',
    ExtraType.none => d.runsOffBat == 0
        ? 'Dot ball'
        : (d.runsOffBat == 4 && d.isBoundary ? 'FOUR' : (d.runsOffBat == 6 && d.isBoundary ? 'SIX' : runs(d.runsOffBat))),
  };
  final w = d.wicket;
  return w == null ? base : '$base - OUT (${w.type.wire.toLowerCase().replaceAll('_', ' ')})';
}

/// Short label inside a ball bubble (port of ballLabel in Premium.kt).
String ballBubbleLabel(Delivery d) {
  final w = d.wicket;
  if (w != null) {
    final completed = switch (d.extra) {
      ExtraType.wide || ExtraType.noBallBye || ExtraType.noBallLegBye || ExtraType.bye || ExtraType.legBye => d.extraRuns,
      _ => d.runsOffBat,
    };
    return (w.type == DismissalType.runOut && completed > 0) ? '${completed}W' : 'W';
  }
  return switch (d.extra) {
    ExtraType.wide => d.extraRuns > 0 ? 'Wd${d.extraRuns}' : 'Wd',
    ExtraType.noBall => d.runsOffBat > 0 ? 'NB+${d.runsOffBat}' : 'NB',
    ExtraType.noBallBye || ExtraType.noBallLegBye => 'NB+${d.extraRuns}',
    ExtraType.bye => 'B${d.extraRuns}',
    ExtraType.legBye => 'LB${d.extraRuns}',
    ExtraType.none => d.runsOffBat == 0 ? '•' : '${d.runsOffBat}',
  };
}
