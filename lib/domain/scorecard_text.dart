import 'models.dart';
import 'scoring.dart';
import 'session.dart';

/// Plain-text helpers used for match lists and sharing.
class ScorecardText {
  static String title(MatchSession s) => '${s.setup.teamA.name} v ${s.setup.teamB.name}';

  static String summaryLine(MatchSession s) {
    final r = s.resultText();
    if (r != null) return r;
    final st = s.currentState;
    final team = s.currentInnings.setup.battingTeam.name;
    final status = s.status == MatchStatus.inningsBreak ? 'innings break' : 'in progress';
    return '$team ${st.totalRuns}/${st.wickets} (${st.oversText} ov) - $status';
  }

  static String dismissalText(InningsRecord rec, BatterStats b) {
    final w = b.dismissal;
    if (w == null) return 'not out';
    final bowler = b.dismissedByBowlerId == null ? '' : rec.setup.bowlingTeam.playerById(b.dismissedByBowlerId!)?.name ?? '';
    final fielder = w.fielderId == null ? '' : rec.setup.bowlingTeam.playerById(w.fielderId!)?.name ?? '';
    return switch (w.type) {
      DismissalType.bowled => 'b $bowler',
      DismissalType.caught => fielder.isEmpty ? 'c & b $bowler' : (fielder == bowler ? 'c & b $bowler' : 'c $fielder b $bowler'),
      DismissalType.lbw => 'lbw b $bowler',
      DismissalType.stumped => 'st $fielder b $bowler',
      DismissalType.hitWicket => 'hit wicket b $bowler',
      DismissalType.runOut => fielder.isEmpty ? 'run out' : 'run out ($fielder)',
      DismissalType.obstructingTheField => 'obstructing the field',
      DismissalType.hitBallTwice => 'hit the ball twice',
    };
  }

  static String describeBall(Delivery d) {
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
    return w == null ? base : '$base - OUT (${w.type.label.toLowerCase()})';
  }

  static String build(MatchSession s) {
    final sb = StringBuffer()..writeln(title(s));
    for (final rec in s.innings) {
      final st = rec.state;
      sb
        ..writeln()
        ..writeln('${rec.setup.battingTeam.name}  ${st.totalRuns}/${st.wickets} (${st.oversText} ov)');
      for (final id in st.batterStats.keys) {
        final b = st.batterStats[id]!;
        final name = rec.setup.battingTeam.playerById(id)?.name ?? '?';
        sb.writeln('  $name  ${b.runs} (${b.ballsFaced})  ${dismissalText(rec, b)}');
      }
      sb.writeln('  Extras ${st.extras.total}');
      for (final id in st.bowlerStats.keys) {
        final b = st.bowlerStats[id]!;
        final name = rec.setup.bowlingTeam.playerById(id)?.name ?? '?';
        sb.writeln('  $name  ${b.oversText(st.rules.ballsPerOver)}-${b.maidens}-${b.runsConceded}-${b.wickets}');
      }
    }
    sb
      ..writeln()
      ..writeln(switch (s.status) {
        MatchStatus.complete => s.resultText() ?? 'Match complete',
        MatchStatus.inningsBreak => 'Innings break',
        _ => 'Match in progress',
      });
    return sb.toString();
  }
}
