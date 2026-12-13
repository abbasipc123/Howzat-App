import 'package:flutter_test/flutter_test.dart';
import 'package:app/domain/codec.dart';
import 'package:app/domain/models.dart';
import 'package:app/domain/scoring.dart';
import 'package:app/domain/session.dart';

Team team(int id, String n, int first) => Team(id, n, [for (var i = 0; i < 4; i++) Player(first + i, '$n ${i + 1}')]);

void main() {
  test('scores a few balls, round-trips through the LCM1 codec', () {
    final setup = MatchSetup(rules: MatchRules(oversPerInnings: 2, playersPerTeam: 4), teamA: team(1, 'Lions', 1), teamB: team(2, 'Tigers', 5), battingFirstTeamId: 1);
    var s = (MatchSession.start(setup, 1, 2, 5) as SessionApplied).session;
    s = (s.record(const BallBowled(Delivery(runsOffBat: 4, isBoundary: true))) as SessionApplied).session;
    s = (s.record(const BallBowled(Delivery(runsOffBat: 1))) as SessionApplied).session;
    s = (s.record(const BallBowled(Delivery(extra: ExtraType.wide))) as SessionApplied).session;
    expect(s.currentState.totalRuns, 6);
    expect(s.currentState.strikerId, 2); // odd run rotated strike

    final text = MatchCodec.encode(s);
    final back = (MatchCodec.decode(text) as SessionApplied).session;
    expect(back.currentState.totalRuns, 6);
    expect(MatchCodec.encode(back), text);
  });

  test('undo restores state', () {
    final setup = MatchSetup(rules: MatchRules(oversPerInnings: 2, playersPerTeam: 4), teamA: team(1, 'A', 1), teamB: team(2, 'B', 5), battingFirstTeamId: 1);
    var s = (MatchSession.start(setup, 1, 2, 5) as SessionApplied).session;
    s = (s.record(const BallBowled(Delivery(runsOffBat: 2))) as SessionApplied).session;
    s = (s.undo() as SessionApplied).session;
    expect(s.currentState.totalRuns, 0);
  });
}
