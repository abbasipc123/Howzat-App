import 'scorecard_text.dart';
import 'scoring.dart';
import 'session.dart';
import 'tournament.dart';

typedef SessionOf = MatchSession? Function(Fixture f);

class FixtureGenerator {
  /// Every team plays every other once (twice with [doubleRound], home/away swapped).
  static List<(String, String)> roundRobin(List<String> teamIds, bool doubleRound) {
    if (teamIds.length < 2) throw ArgumentError('A tournament needs at least 2 teams.');
    if (teamIds.toSet().length != teamIds.length) throw ArgumentError('A team cannot be added twice.');
    final slots = <String?>[...teamIds];
    if (slots.length.isOdd) slots.add(null);
    final n = slots.length;
    final pairs = <(String, String)>[];
    for (var round = 0; round < n - 1; round++) {
      for (var i = 0; i < n ~/ 2; i++) {
        final a = slots[i], b = slots[n - 1 - i];
        if (a != null && b != null) pairs.add((round + i) % 2 == 0 ? (a, b) : (b, a));
      }
      final last = slots.removeAt(n - 1);
      slots.insert(1, last);
    }
    return doubleRound ? [...pairs, ...pairs.map((p) => (p.$2, p.$1))] : pairs;
  }
}

class FinishedFixture {
  const FinishedFixture(this.teamAId, this.teamBId, this.teamARuns, this.teamAOvers, this.teamBRuns, this.teamBOvers, this.winnerId, {this.noResult = false});
  final String teamAId, teamBId;
  final int teamARuns, teamBRuns;
  final double teamAOvers, teamBOvers;
  final String? winnerId;
  final bool noResult;
}

class Standing {
  const Standing({
    required this.teamId, required this.played, required this.won, required this.lost, required this.tied, required this.points,
    required this.runsFor, required this.oversFor, required this.runsAgainst, required this.oversAgainst, this.noResults = 0, this.nrrOverride,
  });
  final String teamId;
  final int played, won, lost, tied, points, runsFor, runsAgainst, noResults;
  final double oversFor, oversAgainst;
  final double? nrrOverride;

  double get computedNetRunRate {
    final scored = oversFor > 0 ? runsFor / oversFor : 0.0;
    final conceded = oversAgainst > 0 ? runsAgainst / oversAgainst : 0.0;
    return scored - conceded;
  }

  double get netRunRate => nrrOverride ?? computedNetRunRate;

  Standing withAdjustment(int extraPoints, double? nrr) => Standing(
        teamId: teamId, played: played, won: won, lost: lost, tied: tied, points: points + extraPoints, runsFor: runsFor, oversFor: oversFor,
        runsAgainst: runsAgainst, oversAgainst: oversAgainst, noResults: noResults, nrrOverride: nrr,
      );
}

class StandingsCalculator {
  static List<Standing> compute(List<String> teamIds, List<FinishedFixture> results, {int winPoints = 2, int tiePoints = 1, int noResultPoints = 1}) {
    final acc = {for (final id in teamIds) id: _Acc()};
    for (final r in results) {
      final a = acc[r.teamAId], b = acc[r.teamBId];
      if (a == null || b == null) continue;
      a.played++;
      b.played++;
      if (r.noResult) {
        a.noResult++;
        b.noResult++;
        continue;
      }
      a.runsFor += r.teamARuns;
      a.oversFor += r.teamAOvers;
      a.runsAgainst += r.teamBRuns;
      a.oversAgainst += r.teamBOvers;
      b.runsFor += r.teamBRuns;
      b.oversFor += r.teamBOvers;
      b.runsAgainst += r.teamARuns;
      b.oversAgainst += r.teamAOvers;
      if (r.winnerId == r.teamAId) {
        a.won++;
        b.lost++;
      } else if (r.winnerId == r.teamBId) {
        b.won++;
        a.lost++;
      } else {
        a.tied++;
        b.tied++;
      }
    }
    return sort([
      for (final id in teamIds)
        Standing(
          teamId: id, played: acc[id]!.played, won: acc[id]!.won, lost: acc[id]!.lost, tied: acc[id]!.tied,
          points: acc[id]!.won * winPoints + acc[id]!.tied * tiePoints + acc[id]!.noResult * noResultPoints,
          runsFor: acc[id]!.runsFor, oversFor: acc[id]!.oversFor, runsAgainst: acc[id]!.runsAgainst, oversAgainst: acc[id]!.oversAgainst,
          noResults: acc[id]!.noResult,
        ),
    ]);
  }

  static List<Standing> sort(List<Standing> s) {
    final l = [...s];
    l.sort((x, y) {
      final p = y.points.compareTo(x.points);
      if (p != 0) return p;
      final n = y.netRunRate.compareTo(x.netRunRate);
      if (n != 0) return n;
      return y.won.compareTo(x.won);
    });
    return l;
  }
}

class _Acc {
  int played = 0, won = 0, lost = 0, tied = 0, noResult = 0, runsFor = 0, runsAgainst = 0;
  double oversFor = 0, oversAgainst = 0;
}

class FixtureResults {
  /// Match team 1 is always the fixture's team A and match team 2 is team B.
  static FinishedFixture? from(Fixture fixture, MatchSession? session) {
    if (fixture.noResult) return FinishedFixture(fixture.teamAId, fixture.teamBId, 0, 0, 0, 0, null, noResult: true);
    if (session == null) return null;
    if (session.status != MatchStatus.complete || session.innings.length < 2) return null;
    final first = session.innings[0], second = session.innings[1];

    String teamIdOf(InningsRecord r) => r.setup.battingTeam.id == 1 ? fixture.teamAId : fixture.teamBId;
    int balls(InningsRecord r) => r.state.wickets >= r.state.maxWickets ? r.state.rules.maxBallsPerInnings : r.state.legalBalls;
    double overs(InningsRecord r) => balls(r) / r.state.rules.ballsPerOver;

    final fr = first.state.totalRuns, sr = second.state.totalRuns;
    final String? winner = sr > fr ? teamIdOf(second) : (fr > sr ? teamIdOf(first) : null);
    final firstId = teamIdOf(first), secondId = teamIdOf(second);
    return firstId == fixture.teamAId
        ? FinishedFixture(firstId, secondId, fr, overs(first), sr, overs(second), winner)
        : FinishedFixture(secondId, firstId, sr, overs(second), fr, overs(first), winner);
  }
}

class TournamentLogic {
  static List<Fixture> leagueFixtures(Tournament t) => t.fixtures.where((f) => f.stage == Stage.league).toList();

  static List<FinishedFixture> leagueResults(Tournament t, SessionOf sessionOf) =>
      leagueFixtures(t).map((f) => FixtureResults.from(f, sessionOf(f))).whereType<FinishedFixture>().toList();

  static List<Standing> standings(Tournament t, SessionOf sessionOf) {
    final base = StandingsCalculator.compute(t.teams.map((x) => x.id).toList(), leagueResults(t, sessionOf));
    final adjusted = base.map((s) {
      final adj = t.adjustments[s.teamId];
      return adj == null ? s : s.withAdjustment(adj.points, adj.netRunRate);
    }).toList();
    return StandingsCalculator.sort(adjusted);
  }

  static bool isDecided(Fixture f, MatchSession? s) => f.noResult || s?.status == MatchStatus.complete;

  static bool leagueComplete(Tournament t, SessionOf sessionOf) {
    final league = leagueFixtures(t);
    return league.isNotEmpty && league.every((f) => isDecided(f, sessionOf(f)));
  }

  static String? fixtureWinner(Fixture f, MatchSession? s) => f.winnerOverride ?? FixtureResults.from(f, s)?.winnerId;

  static String? fixtureWinnerIn(Tournament t, Fixture f, SessionOf sessionOf) {
    final w = fixtureWinner(f, sessionOf(f));
    if (w != null) return w;
    if (f.noResult && f.stage == Stage.finalMatch) {
      final order = standings(t, sessionOf).map((s) => s.teamId).toList();
      int rank(String id) => order.indexOf(id) < 0 ? 1 << 30 : order.indexOf(id);
      return rank(f.teamAId) <= rank(f.teamBId) ? f.teamAId : f.teamBId;
    }
    return null;
  }

  /// Knockout fixtures that can be created now (semi-finals, then the final), or empty.
  static List<Fixture> nextKnockouts(Tournament t, SessionOf sessionOf) {
    if (!leagueComplete(t, sessionOf)) return [];
    if (t.fixtures.any((f) => f.stage == Stage.finalMatch)) return [];
    final next = (t.fixtures.isEmpty ? 0 : t.fixtures.map((f) => f.number).reduce((a, b) => a > b ? a : b)) + 1;
    final semis = t.fixtures.where((f) => f.stage == Stage.semi1 || f.stage == Stage.semi2).toList();

    if (semis.isEmpty) {
      final table = standings(t, sessionOf).map((s) => s.teamId).toList();
      if (table.length >= 4) {
        return [
          Fixture(number: next, teamAId: table[0], teamBId: table[3], stage: Stage.semi1),
          Fixture(number: next + 1, teamAId: table[1], teamBId: table[2], stage: Stage.semi2),
        ];
      }
      return [Fixture(number: next, teamAId: table[0], teamBId: table[1], stage: Stage.finalMatch)];
    }
    semis.sort((a, b) => a.stage.compareTo(b.stage));
    final winners = semis.map((f) => fixtureWinner(f, sessionOf(f))).toList();
    if (winners.length == 2 && winners.every((w) => w != null)) {
      return [Fixture(number: next, teamAId: winners[0]!, teamBId: winners[1]!, stage: Stage.finalMatch)];
    }
    return [];
  }

  static String? champion(Tournament t, SessionOf sessionOf) {
    final f = t.fixtures.where((x) => x.stage == Stage.finalMatch).firstOrNull;
    return f == null ? null : fixtureWinnerIn(t, f, sessionOf);
  }
}

class TournamentText {
  static String build(Tournament t, SessionOf sessionOf) {
    String name(String id) => t.teams.where((x) => x.id == id).firstOrNull?.name ?? '?';
    final sb = StringBuffer()
      ..writeln(t.name)
      ..writeln();
    if (t.venue.trim().isNotEmpty) sb.writeln('Venue: ${t.venue}');
    sb.writeln('Format: ${t.overs} overs, ${t.ballsPerOver} balls per over');
    final champ = TournamentLogic.champion(t, sessionOf);
    if (champ != null) sb.writeln('CHAMPION: ${name(champ)}');
    sb
      ..writeln()
      ..writeln('POINTS TABLE')
      ..writeln('Team          P  W  L  T NR Pts     NRR');
    for (final s in TournamentLogic.standings(t, sessionOf)) {
      final n = name(s.teamId);
      sb.writeln('${(n.length > 10 ? n.substring(0, 10) : n).padRight(10)} ${'${s.played}'.padLeft(2)} ${'${s.won}'.padLeft(2)} ${'${s.lost}'.padLeft(2)} ${'${s.tied}'.padLeft(2)} ${'${s.noResults}'.padLeft(2)} ${'${s.points}'.padLeft(3)} ${(s.netRunRate >= 0 ? '+' : '') + s.netRunRate.toStringAsFixed(3)}');
    }
    sb
      ..writeln()
      ..writeln('RESULTS');
    for (final f in t.fixtures) {
      final s = sessionOf(f);
      final status = f.noResult ? 'no result' : (s == null ? 'not played' : ScorecardText.summaryLine(s));
      final stage = f.stage == Stage.league ? '' : '${f.stage}: ';
      sb.writeln('${f.number}. $stage${name(f.teamAId)} v ${name(f.teamBId)}: $status');
    }
    return sb.toString();
  }
}
