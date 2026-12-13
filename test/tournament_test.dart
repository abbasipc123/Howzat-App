import 'package:flutter_test/flutter_test.dart';
import 'package:app/domain/tournament.dart';
import 'package:app/domain/tournament_logic.dart';
import 'package:app/domain/discover.dart';

void main() {
  test('round robin: 4 teams = 6 fixtures, 5 teams = 10, double doubles', () {
    expect(FixtureGenerator.roundRobin(['a', 'b', 'c', 'd'], false).length, 6);
    expect(FixtureGenerator.roundRobin(['a', 'b', 'c', 'd', 'e'], false).length, 10);
    expect(FixtureGenerator.roundRobin(['a', 'b', 'c', 'd'], true).length, 12);
  });

  test('standings: win = 2 points, ordered by points then NRR', () {
    final s = StandingsCalculator.compute(['a', 'b'], [const FinishedFixture('a', 'b', 100, 10, 80, 10, 'a')]);
    expect(s.first.teamId, 'a');
    expect(s.first.points, 2);
    expect(s.first.netRunRate, closeTo(2.0, 1e-9));
  });

  test('public ids and search helpers match the Kotlin rules', () {
    expect(publicDocId('u1', 'm1'), 'u1_m1');
    expect(SearchText.words('Red  LIONS red'), ['red', 'lions']);
    expect(Usernames.problem('ab'), isNotNull);
    expect(Usernames.problem('@ali.khan'), isNull);
  });
}
