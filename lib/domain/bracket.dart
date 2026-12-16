import 'session.dart';
import 'tournament.dart';
import 'tournament_logic.dart';

/// Port of Bracket.kt: the knockout bracket, built from the points table and knockout fixtures.
class BracketSlot {
  const BracketSlot(this.teamId, this.teamName, this.label, {this.score, this.isWinner = false});
  final String? teamId, teamName, score;
  final String label;
  final bool isWinner;
}

/// [fixtureNumber] is null while the fixture has not been created ([projected]).
class BracketMatch {
  const BracketMatch(this.title, this.fixtureNumber, this.a, this.b, {this.decided = false});
  final String title;
  final int? fixtureNumber;
  final BracketSlot a, b;
  final bool decided;
  bool get projected => fixtureNumber == null;
}

class BracketRound {
  const BracketRound(this.title, this.matches);
  final String title;
  final List<BracketMatch> matches;
}

class BracketView {
  const BracketView(this.rounds, this.championId, this.championName, this.leagueRemaining);
  final List<BracketRound> rounds;
  final String? championId, championName;
  final int leagueRemaining;
}

String? fixtureScore(MatchSession? s, String teamName) {
  final r = s?.innings.where((r) => r.setup.battingTeam.name.toLowerCase() == teamName.toLowerCase()).lastOrNull;
  return r == null ? null : '${r.state.totalRuns}/${r.state.wickets} (${r.state.oversText})';
}

class BracketBuilder {
  static BracketView build(Tournament t, SessionOf sessionOf) {
    String nameOf(String id) => t.teams.where((x) => x.id == id).firstOrNull?.name ?? '?';
    final qualified = TournamentLogic.qualifiers(t, sessionOf);
    final table = qualified.map((q) => q.$1).toList();
    String seed(String id) => TournamentLogic.isKnockout(t) ? '' : qualified.where((q) => q.$1 == id).firstOrNull?.$2 ?? '';

    BracketSlot seedSlot(int i) => i < table.length ? BracketSlot(table[i], nameOf(table[i]), qualified[i].$2) : const BracketSlot(null, null, 'TBD');

    BracketMatch match(String title, Fixture? f, BracketSlot a, BracketSlot b) {
      if (f == null) return BracketMatch(title, null, a, b);
      final s = sessionOf(f);
      final winner = TournamentLogic.fixtureWinnerIn(t, f, sessionOf);
      BracketSlot slot(String id) => BracketSlot(id, nameOf(id), seed(id), score: fixtureScore(s, nameOf(id)), isWinner: winner == id);
      return BracketMatch(title, f.number, slot(f.teamAId), slot(f.teamBId), decided: TournamentLogic.isDecided(f, s));
    }

    Fixture? stage(String name) => t.fixtures.where((f) => f.stage == name).firstOrNull;
    final semi1 = stage(Stage.semi1), semi2 = stage(Stage.semi2), fin = stage(Stage.finalMatch);
    final rounds = <BracketRound>[];
    if (TournamentLogic.isKnockout(t)) {
      final stages = <String, List<Fixture>>{};
      for (final f in [...t.fixtures]..sort((a, b) => a.number.compareTo(b.number))) {
        final title = f.stage == Stage.semi1 || f.stage == Stage.semi2 ? 'Semi-finals' : (f.stage == Stage.league ? 'Matches' : f.stage);
        stages.putIfAbsent(title, () => []).add(f);
      }
      for (final e in stages.entries) {
        rounds.add(BracketRound(e.key, [
          for (final f in e.value)
            match('Match ${f.number}', f, BracketSlot(f.teamAId, nameOf(f.teamAId), ''), BracketSlot(f.teamBId, nameOf(f.teamBId), '')),
        ]));
      }
    } else if (table.length >= 4) {
      rounds.add(BracketRound('Semi-finals', [
        match('Semi-final 1', semi1, seedSlot(0), seedSlot(3)),
        match('Semi-final 2', semi2, seedSlot(1), seedSlot(2)),
      ]));
      BracketSlot winnerSlot(Fixture? f, String waiting) {
        final id = f == null ? null : TournamentLogic.fixtureWinner(f, sessionOf(f));
        return id == null ? BracketSlot(null, null, waiting) : BracketSlot(id, nameOf(id), seed(id));
      }

      rounds.add(BracketRound('Final', [match('Final', fin, winnerSlot(semi1, 'Winner SF1'), winnerSlot(semi2, 'Winner SF2'))]));
    } else if (table.length >= 2) {
      rounds.add(BracketRound('Final', [match('Final', fin, seedSlot(0), seedSlot(1))]));
    }
    final champ = TournamentLogic.champion(t, sessionOf);
    final remaining = TournamentLogic.leagueFixtures(t).where((f) => !TournamentLogic.isDecided(f, sessionOf(f))).length;
    return BracketView(rounds, champ, champ == null ? null : nameOf(champ), remaining);
  }
}
