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
  /// The fixtures that count towards the table. In a knockout, all of them do.
  static List<Fixture> leagueFixtures(Tournament t) => isKnockout(t) ? t.fixtures : t.fixtures.where((f) => f.stage == Stage.league).toList();

  static bool isKnockout(Tournament t) => t.format == 'Knockout';

  /// Stage name of match [index] in a knockout round that [alive] teams enter.
  static String knockoutStage(int alive, int index) {
    if (alive <= 2) return Stage.finalMatch;
    if (alive <= 4) return index == 0 ? Stage.semi1 : Stage.semi2;
    return alive == 8 ? 'Quarter-final' : 'Round of $alive';
  }

  /// The next knockout round, from the winners of the matches so far.
  static List<Fixture> _nextRound(Tournament t, SessionOf sessionOf) {
    if (t.fixtures.isEmpty || t.fixtures.any((f) => f.stage == Stage.finalMatch)) return [];
    final ordered = [...t.fixtures]..sort((a, b) => a.number.compareTo(b.number));
    final out = <String>{};
    for (final f in ordered) {
      final winner = fixtureWinner(f, sessionOf(f));
      if (winner == null) return []; // still to be played or decided
      out.add(winner == f.teamAId ? f.teamBId : f.teamAId);
    }
    final last = ordered.where((f) => f.stage == ordered.last.stage).toList();
    final played = {for (final f in last) ...[f.teamAId, f.teamBId]};
    // Teams that had a bye go first, so they play in this round.
    final alive = [
      for (final x in t.teams)
        if (!out.contains(x.id) && !played.contains(x.id)) x.id,
      for (final f in last)
        if (!out.contains(fixtureWinner(f, sessionOf(f)))) fixtureWinner(f, sessionOf(f))!,
    ];
    final next = ordered.last.number + 1;
    return [
      for (var i = 0; i + 1 < alive.length; i += 2)
        Fixture(number: next + i ~/ 2, teamAId: alive[i], teamBId: alive[i + 1], stage: knockoutStage(alive.length, i ~/ 2)),
    ];
  }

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

  /// The points table of one group.
  static List<Standing> groupStandings(Tournament t, SessionOf sessionOf, int group) =>
      standings(t, sessionOf).where((s) => t.groups[group].contains(s.teamId)).toList();

  /// Teams in knockout seed order, each with its table position. The semi-finals
  /// are seed 1 v 4 and seed 2 v 3.
  static List<(String, String)> qualifiers(Tournament t, SessionOf sessionOf) {
    if (!t.hasGroups) {
      const places = ['1st', '2nd', '3rd', '4th'];
      final table = standings(t, sessionOf);
      return [for (var i = 0; i < table.length && i < 4; i++) (table[i].teamId, places[i])];
    }
    final tables = [for (var g = 0; g < t.groups.length; g++) groupStandings(t, sessionOf, g)];
    (String, String) at(int g, int place) => (tables[g][place].teamId, '${place == 0 ? '1st' : '2nd'} ${Tournament.groupName(g)}');
    if (tables.length == 2) return [at(0, 0), at(1, 0), at(0, 1), at(1, 1)]; // A1 v B2, B1 v A2
    if (tables.length >= 4) return [at(0, 0), at(2, 0), at(3, 0), at(1, 0)]; // A1 v B1, C1 v D1
    // Three groups: the winners plus the best runner-up.
    final winners = StandingsCalculator.sort([for (final x in tables) x[0]]);
    final second = StandingsCalculator.sort([for (final x in tables) x[1]]).first;
    (String, String) label(Standing s, String place) => (s.teamId, '$place ${Tournament.groupName(t.groupOf(s.teamId))}');
    final seeds = [for (final w in winners) label(w, '1st'), label(second, '2nd')];
    // Two teams from one group should not meet again in the semi-final.
    if (t.groupOf(seeds[0].$1) == t.groupOf(seeds[3].$1)) return [seeds[1], seeds[0], seeds[2], seeds[3]];
    return seeds;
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
    if (isKnockout(t)) return _nextRound(t, sessionOf);
    if (!leagueComplete(t, sessionOf)) return [];
    if (t.fixtures.any((f) => f.stage == Stage.finalMatch)) return [];
    final next = (t.fixtures.isEmpty ? 0 : t.fixtures.map((f) => f.number).reduce((a, b) => a > b ? a : b)) + 1;
    final semis = t.fixtures.where((f) => f.stage == Stage.semi1 || f.stage == Stage.semi2).toList();

    if (semis.isEmpty) {
      final table = qualifiers(t, sessionOf).map((q) => q.$1).toList();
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
    for (var g = 0; g < (t.hasGroups ? t.groups.length : 1); g++) {
      sb
        ..writeln()
        ..writeln(t.hasGroups ? '${Tournament.groupName(g).toUpperCase()} TABLE' : 'POINTS TABLE')
        ..writeln('Team          P  W  L  T NR Pts     NRR');
      for (final s in t.hasGroups ? TournamentLogic.groupStandings(t, sessionOf, g) : TournamentLogic.standings(t, sessionOf)) {
      final n = name(s.teamId);
      sb.writeln('${(n.length > 10 ? n.substring(0, 10) : n).padRight(10)} ${'${s.played}'.padLeft(2)} ${'${s.won}'.padLeft(2)} ${'${s.lost}'.padLeft(2)} ${'${s.tied}'.padLeft(2)} ${'${s.noResults}'.padLeft(2)} ${'${s.points}'.padLeft(3)} ${(s.netRunRate >= 0 ? '+' : '') + s.netRunRate.toStringAsFixed(3)}');
    }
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
