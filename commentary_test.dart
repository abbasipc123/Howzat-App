import 'package:flutter_test/flutter_test.dart';
import 'package:app/domain/commentary.dart';
import 'package:app/domain/models.dart';
import 'package:app/domain/scoring.dart';
import 'package:app/domain/session.dart';

Team team(int id, String n, int first) => Team(id, n, [for (var i = 0; i < 4; i++) Player(first + i, '$n ${i + 1}')]);

void main() {
  test('commentary groups deliveries into overs with names and score', () {
    final setup = MatchSetup(rules: MatchRules(oversPerInnings: 2, playersPerTeam: 4), teamA: team(1, 'Lions', 1), teamB: team(2, 'Tigers', 5), battingFirstTeamId: 1);
    var s = (MatchSession.start(setup, 1, 2, 5) as SessionApplied).session;
    s = (s.record(const BallBowled(Delivery(runsOffBat: 4, isBoundary: true))) as SessionApplied).session;
    s = (s.record(const BallBowled(Delivery(runsOffBat: 1))) as SessionApplied).session;
    s = (s.record(const BallBowled(Delivery(extra: ExtraType.wide))) as SessionApplied).session;

    final overs = Commentary.overs(s.currentInnings);
    expect(overs.length, 1);
    expect(overs.first.number, 1);
    expect(overs.first.balls.length, 3);
    expect(overs.first.runs, 6);
    expect(overs.first.scoreRuns, 6);
    expect(overs.first.balls.first.overBall, '0.1');
    expect(overs.first.balls.first.bowlerName, 'Tigers 1');
    expect(overs.first.balls.first.batterName, 'Lions 1');
    expect(ballBubbleLabel(overs.first.balls.last.delivery), 'Wd');
    expect(describeBallText(overs.first.balls.first.delivery), 'FOUR');
  });
}
