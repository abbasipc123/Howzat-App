import 'discover.dart';
import 'session.dart';
import 'models.dart';

/// Port of PublicProfiles.kt: public team and player numbers, worked out from shared scorecards.
/// A team or player is matched by short id when both sides have one, otherwise by name.
enum MatchOutcome {
  win('W'),
  loss('L'),
  tie('T'),
  noResult('NR'),
  live('LIVE');

  const MatchOutcome(this.short);
  final String short;
}

class DecodedPublicMatch {
  DecodedPublicMatch(this.match) : session = match.session;
  final PublicMatch match;
  final MatchSession? session;
  int get whenMillis => match.details.startMillis ?? match.publishedAt;
}

class TeamMatchLine {
  const TeamMatchLine({
    required this.match, required this.opponent, required this.outcome, required this.whenMillis,
    this.runsFor, this.runsAgainst, this.wicketsTaken, this.scoreFor, this.scoreAgainst,
  });
  final PublicMatch match;
  final String opponent;
  final MatchOutcome outcome;
  final int whenMillis;
  final int? runsFor, runsAgainst, wicketsTaken;
  final String? scoreFor, scoreAgainst;
}

double? _avg(List<int> l) => l.isEmpty ? null : l.reduce((a, b) => a + b) / l.length;
int _sum<T>(Iterable<T> l, int Function(T) f) => l.fold(0, (a, b) => a + f(b));

/// [lines] are newest first.
class TeamRecord {
  const TeamRecord(this.lines);
  final List<TeamMatchLine> lines;

  List<TeamMatchLine> get _finished => lines.where((l) => l.outcome != MatchOutcome.live).toList();
  int get liveCount => lines.where((l) => l.outcome == MatchOutcome.live).length;
  int get played => _finished.length;
  int count(MatchOutcome o) => _finished.where((l) => l.outcome == o).length;
  int get wins => count(MatchOutcome.win);
  int get losses => count(MatchOutcome.loss);
  int get ties => count(MatchOutcome.tie);
  int get noResults => count(MatchOutcome.noResult);
  double? percent(int n) => played == 0 ? null : n * 100 / played;
  double? get winRate => percent(wins);

  List<int> get _batted => _finished.map((l) => l.runsFor).whereType<int>().toList();
  double? get averageRuns => _avg(_batted);
  double? get averageConceded => _avg(_finished.map((l) => l.runsAgainst).whereType<int>().toList());
  double? get averageWickets => _avg(_finished.map((l) => l.wicketsTaken).whereType<int>().toList());
  int? get highestTotal => _batted.isEmpty ? null : _batted.reduce((a, b) => a > b ? a : b);
  int? get lowestTotal => _batted.isEmpty ? null : _batted.reduce((a, b) => a < b ? a : b);

  /// Oldest first.
  List<int> recentRuns([int n = 5]) => _batted.take(n).toList().reversed.toList();
  List<MatchOutcome> recentForm([int n = 5]) => _finished.take(n).map((l) => l.outcome).toList().reversed.toList();
}

class PublicInnings {
  const PublicInnings(this.match, this.opponent, this.whenMillis, this.runs, this.balls, this.fours, this.sixes, this.out);
  final PublicMatch match;
  final String opponent;
  final int whenMillis, runs, balls, fours, sixes;
  final bool out;
  double? get strikeRate => balls > 0 ? runs * 100 / balls : null;
  String get scoreText => out ? '$runs' : '$runs*';
}

class PublicSpell {
  const PublicSpell(this.match, this.opponent, this.whenMillis, this.legalBalls, this.ballsPerOver, this.maidens, this.runsConceded, this.wickets);
  final PublicMatch match;
  final String opponent;
  final int whenMillis, legalBalls, ballsPerOver, maidens, runsConceded, wickets;
  double get overs => legalBalls / ballsPerOver;
  String get oversText => '${legalBalls ~/ ballsPerOver}.${legalBalls % ballsPerOver}';
  double? get economy => legalBalls > 0 ? runsConceded / overs : null;
  String get figuresText => '$wickets/$runsConceded';
}

class PlayerMatchLine {
  const PlayerMatchLine(this.match, this.opponent, this.whenMillis, this.batting, this.bowling);
  final PublicMatch match;
  final String opponent;
  final int whenMillis;
  final PublicInnings? batting;
  final PublicSpell? bowling;
}

/// A player's career for one team. [lines] are newest first.
class PlayerCareer {
  PlayerCareer(this.name, this.lines)
      : battingInnings = lines.reversed.map((l) => l.batting).whereType<PublicInnings>().toList(),
        bowlingSpells = lines.reversed.map((l) => l.bowling).whereType<PublicSpell>().toList();
  final String name;
  final List<PlayerMatchLine> lines;
  /// Oldest first.
  final List<PublicInnings> battingInnings;
  final List<PublicSpell> bowlingSpells;

  int get matches => lines.length;
  int get innings => battingInnings.length;
  int get runs => _sum(battingInnings, (i) => i.runs);
  int get ballsFaced => _sum(battingInnings, (i) => i.balls);
  int get fours => _sum(battingInnings, (i) => i.fours);
  int get sixes => _sum(battingInnings, (i) => i.sixes);
  int get notOuts => battingInnings.where((i) => !i.out).length;
  int get fifties => battingInnings.where((i) => i.runs >= 50 && i.runs <= 99).length;
  int get hundreds => battingInnings.where((i) => i.runs >= 100).length;
  int get ducks => battingInnings.where((i) => i.out && i.runs == 0).length;
  double? get average => innings - notOuts > 0 ? runs / (innings - notOuts) : null;
  double? get strikeRate => ballsFaced > 0 ? runs * 100 / ballsFaced : null;

  PublicInnings? get highest {
    PublicInnings? best;
    for (final i in battingInnings) {
      if (best == null || i.runs > best.runs || (i.runs == best.runs && !i.out && best.out)) best = i;
    }
    return best;
  }

  /// Career average after each innings (null until the first dismissal).
  List<double?> get runningAverage {
    var total = 0, out = 0;
    return battingInnings.map((i) {
      total += i.runs;
      if (i.out) out++;
      return out > 0 ? total / out : null;
    }).toList();
  }

  int get spells => bowlingSpells.length;
  int get wickets => _sum(bowlingSpells, (s) => s.wickets);
  int get legalBalls => _sum(bowlingSpells, (s) => s.legalBalls);
  int get runsConceded => _sum(bowlingSpells, (s) => s.runsConceded);
  int get maidens => _sum(bowlingSpells, (s) => s.maidens);
  double get _overs => bowlingSpells.fold(0.0, (a, s) => a + s.overs);
  String get oversText {
    final bpo = bowlingSpells.isEmpty ? 6 : bowlingSpells.last.ballsPerOver;
    return '${legalBalls ~/ bpo}.${legalBalls % bpo}';
  }

  double? get economy => _overs > 0 ? runsConceded / _overs : null;
  double? get bowlingAverage => wickets > 0 ? runsConceded / wickets : null;
  double? get bowlingStrikeRate => wickets > 0 ? legalBalls / wickets : null;
  int get threeWicketHauls => bowlingSpells.where((s) => s.wickets >= 3).length;
  PublicSpell? get bestFigures {
    PublicSpell? best;
    for (final s in bowlingSpells) {
      if (best == null || s.wickets > best.wickets || (s.wickets == best.wickets && s.runsConceded < best.runsConceded)) best = s;
    }
    return best;
  }

  /// Worked out from results only: a wicket counts like about 20 runs.
  String get role {
    if (battingInnings.isEmpty && bowlingSpells.isEmpty) return 'Squad member';
    if (bowlingSpells.isEmpty) return 'Batter';
    if (battingInnings.isEmpty) return 'Bowler';
    final bat = runs, bowl = wickets * 20;
    if (bat > bowl * 2) return 'Batter';
    if (bowl > bat * 2) return 'Bowler';
    if (bat == 0 && bowl == 0) return legalBalls > ballsFaced ? 'Bowler' : 'Batter';
    return 'All-rounder';
  }
}

class PublicProfiles {
  static bool _same(String a, String b) => a.trim().toLowerCase() == b.trim().toLowerCase();
  static bool _isTeam(Team t, String name, String code) => (code.isNotEmpty && t.code.isNotEmpty) ? t.code == code : _same(t.name, name);
  static bool _isPlayer(Player p, String name, String code) => (code.isNotEmpty && p.code.isNotEmpty) ? p.code == code : _same(p.name, name);

  static bool _involves(DecodedPublicMatch d, String name, String code) {
    final s = d.session?.setup;
    return s != null ? _isTeam(s.teamA, name, code) || _isTeam(s.teamB, name, code) : _same(d.match.teamA, name) || _same(d.match.teamB, name);
  }

  static TeamRecord teamRecord(String name, List<DecodedPublicMatch> decoded, int now, [String code = '']) {
    final lines = [for (final d in decoded) if (_involves(d, name, code)) _teamLine(name, d, now, code)]
      ..sort((a, b) => b.whenMillis.compareTo(a.whenMillis));
    return TeamRecord(lines);
  }

  static TeamMatchLine _teamLine(String name, DecodedPublicMatch d, int now, String code) {
    final m = d.match;
    final session = d.session;
    final opponent = session != null
        ? (_isTeam(session.setup.teamA, name, code) ? session.setup.teamB : session.setup.teamA).name
        : (_same(m.teamA, name) ? m.teamB : m.teamA);
    InningsRecord? own, against;
    for (final r in session?.innings ?? const <InningsRecord>[]) {
      if (_isTeam(r.setup.battingTeam, name, code)) own = r;
      if (_isTeam(r.setup.bowlingTeam, name, code)) against = r;
    }
    final rf = own?.state.totalRuns, ra = against?.state.totalRuns;
    final MatchOutcome outcome;
    if (session == null || session.status != MatchStatus.complete || session.innings.length < 2) {
      outcome = m.isLiveNow(now) ? MatchOutcome.live : MatchOutcome.noResult;
    } else if (rf == null || ra == null) {
      outcome = MatchOutcome.noResult;
    } else {
      outcome = rf > ra ? MatchOutcome.win : (rf < ra ? MatchOutcome.loss : MatchOutcome.tie);
    }
    String? score(InningsRecord? r) => r == null ? null : '${r.state.totalRuns}/${r.state.wickets} (${r.state.oversText})';
    return TeamMatchLine(
      match: m, opponent: opponent, outcome: outcome, whenMillis: d.whenMillis, runsFor: rf, runsAgainst: ra,
      wicketsTaken: against?.state.wickets, scoreFor: score(own), scoreAgainst: score(against),
    );
  }

  /// Career of a player while playing for the team. Opponents with the same name are ignored.
  static PlayerCareer playerCareer(String teamName, String playerName, List<DecodedPublicMatch> decoded, [String teamCode = '', String playerCode = '']) {
    final lines = [for (final d in decoded) _playerLine(teamName, playerName, d, teamCode, playerCode)].whereType<PlayerMatchLine>().toList()
      ..sort((a, b) => b.whenMillis.compareTo(a.whenMillis));
    return PlayerCareer(playerName.trim(), lines);
  }

  static PlayerMatchLine? _playerLine(String teamName, String playerName, DecodedPublicMatch d, String teamCode, String playerCode) {
    final session = d.session;
    if (session == null) return null;
    final side = [session.setup.teamA, session.setup.teamB].where((t) => _isTeam(t, teamName, teamCode)).firstOrNull;
    if (side == null || !side.players.any((p) => _isPlayer(p, playerName, playerCode))) return null;
    final opponent = (side.id == session.setup.teamA.id ? session.setup.teamB : session.setup.teamA).name;
    PublicInnings? batting;
    PublicSpell? bowling;
    for (final inn in session.innings) {
      if (_isTeam(inn.setup.battingTeam, teamName, teamCode)) {
        final id = inn.setup.battingTeam.players.where((p) => _isPlayer(p, playerName, playerCode)).firstOrNull?.id;
        final s = id == null ? null : inn.state.batterStats[id];
        if (s != null && (s.ballsFaced > 0 || s.isOut)) {
          batting = PublicInnings(d.match, opponent, d.whenMillis, s.runs, s.ballsFaced, s.fours, s.sixes, s.isOut);
        }
      }
      if (_isTeam(inn.setup.bowlingTeam, teamName, teamCode)) {
        final id = inn.setup.bowlingTeam.players.where((p) => _isPlayer(p, playerName, playerCode)).firstOrNull?.id;
        final s = id == null ? null : inn.state.bowlerStats[id];
        if (s != null && (s.legalBalls > 0 || s.runsConceded > 0)) {
          bowling = PublicSpell(d.match, opponent, d.whenMillis, s.legalBalls, inn.setup.rules.ballsPerOver, s.maidens, s.runsConceded, s.wickets);
        }
      }
    }
    return PlayerMatchLine(d.match, opponent, d.whenMillis, batting, bowling);
  }
}
