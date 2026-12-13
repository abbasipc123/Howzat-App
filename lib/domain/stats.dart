import 'models.dart';
import 'scorecard_text.dart';
import 'session.dart';
import 'tournament.dart' show ManualEntry;

class Fmt {
  static String one(double x) => x.toStringAsFixed(1);
  static String two(double x) => x.toStringAsFixed(2);
  static String opt(double? x) => x == null ? '-' : two(x);
  static String sig3(double? x) {
    if (x == null || x.isNaN || x.isInfinite) return '-';
    final a = x.abs();
    if (a >= 99.95) return x.toStringAsFixed(0);
    if (a >= 9.995) return x.toStringAsFixed(1);
    return x.toStringAsFixed(2);
  }
}

class MatchInput {
  const MatchInput(this.session, this.timeMillis, [this.id]);
  final MatchSession session;
  final int timeMillis;
  final String? id;
}

class BattingInnings {
  const BattingInnings(this.timeMillis, this.label, this.teamName, this.runs, this.balls, this.fours, this.sixes, this.notOut, [this.matchId]);
  final int timeMillis, runs, balls, fours, sixes;
  final String label, teamName;
  final bool notOut;
  final String? matchId;
}

class BowlingSpell {
  const BowlingSpell(this.timeMillis, this.label, this.teamName, this.balls, this.ballsPerOver, this.maidens, this.runs, this.wickets, [this.matchId]);
  final int timeMillis, balls, ballsPerOver, maidens, runs, wickets;
  final String label, teamName;
  final String? matchId;
  String get oversText => '${balls ~/ ballsPerOver}.${balls % ballsPerOver}';
}

class PlayerStats {
  const PlayerStats({
    required this.key, required this.name, required this.batting, required this.bowling, required this.catches, required this.stumpings,
    required this.runOuts, required this.matches, this.code = '',
  });
  final String key, name, code;
  final List<BattingInnings> batting;
  final List<BowlingSpell> bowling;
  final int catches, stumpings, runOuts, matches;

  int get innings => batting.length;
  int get notOuts => batting.where((b) => b.notOut).length;
  int get runs => batting.fold(0, (a, b) => a + b.runs);
  int get ballsFaced => batting.fold(0, (a, b) => a + b.balls);
  int get fours => batting.fold(0, (a, b) => a + b.fours);
  int get sixes => batting.fold(0, (a, b) => a + b.sixes);
  int get fifties => batting.where((b) => b.runs >= 50 && b.runs <= 99).length;
  int get hundreds => batting.where((b) => b.runs >= 100).length;
  int get ducks => batting.where((b) => b.runs == 0 && !b.notOut).length;

  BattingInnings? get highScore {
    if (batting.isEmpty) return null;
    return batting.reduce((a, b) {
      if (b.runs != a.runs) return b.runs > a.runs ? b : a;
      return (b.notOut ? 1 : 0) > (a.notOut ? 1 : 0) ? b : a;
    });
  }

  String get highScoreText => highScore == null ? '-' : '${highScore!.runs}${highScore!.notOut ? '*' : ''}';
  double? get battingAverage {
    final outs = innings - notOuts;
    return outs == 0 ? null : runs / outs;
  }

  double get strikeRate => ballsFaced == 0 ? 0 : runs * 100 / ballsFaced;

  int get ballsBowled => bowling.fold(0, (a, b) => a + b.balls);
  double get oversBowled => bowling.fold(0.0, (a, b) => a + b.balls / b.ballsPerOver);
  String get oversText {
    final bpo = bowling.isEmpty ? 6 : bowling.first.ballsPerOver;
    return '${ballsBowled ~/ bpo}.${ballsBowled % bpo}';
  }

  int get maidens => bowling.fold(0, (a, b) => a + b.maidens);
  int get runsConceded => bowling.fold(0, (a, b) => a + b.runs);
  int get wickets => bowling.fold(0, (a, b) => a + b.wickets);
  double? get economy => oversBowled == 0 ? null : runsConceded / oversBowled;
  double? get bowlingAverage => wickets == 0 ? null : runsConceded / wickets;

  BowlingSpell? get bestBowling {
    if (bowling.isEmpty) return null;
    return bowling.reduce((a, b) {
      if (b.wickets != a.wickets) return b.wickets > a.wickets ? b : a;
      return b.runs < a.runs ? b : a;
    });
  }

  String get bestBowlingText => bestBowling == null ? '-' : '${bestBowling!.wickets}/${bestBowling!.runs}';
  int get fielding => catches + stumpings + runOuts;
  int get mvpPoints => runs + fours + 2 * sixes + 25 * wickets + 10 * maidens + 10 * fielding;
}

class StatsFilter {
  const StatsFilter({this.fromMillis, this.toMillis, this.teamNames, this.skipAutoNamed = true});
  final int? fromMillis, toMillis;
  final Set<String>? teamNames;
  final bool skipAutoNamed;
}

enum StatsPeriod {
  allTime('All time'),
  thisYear('This year'),
  thisQuarter('This quarter'),
  lastQuarter('Last quarter');

  const StatsPeriod(this.label);
  final String label;

  /// (from, to) in millis; "to" excluded; null = no limit.
  (int?, int?) range(int now) {
    if (this == allTime) return (null, null);
    final d = DateTime.fromMillisecondsSinceEpoch(now);
    final quarter = (d.month - 1) ~/ 3;
    int start(int y, int q) => DateTime(y, q * 3 + 1, 1).millisecondsSinceEpoch;
    switch (this) {
      case thisYear:
        return (start(d.year, 0), start(d.year + 1, 0));
      case thisQuarter:
        return (start(d.year, quarter), start(d.year, quarter + 1));
      case lastQuarter:
        return quarter == 0 ? (start(d.year - 1, 3), start(d.year, 0)) : (start(d.year, quarter - 1), start(d.year, quarter));
      case allTime:
        return (null, null);
    }
  }
}

class _Acc {
  _Acc(this.name, this.code);
  String name;
  final String code;
  int nameTime = -1 << 62;
  final batting = <BattingInnings>[];
  final bowling = <BowlingSpell>[];
  int catches = 0, stumpings = 0, runOuts = 0;
  final matchKeys = <String>{};
}

class StatsCalculator {
  static bool isAutoName(String team, String player) {
    final prefix = '$team ';
    return player.startsWith(prefix) && player.length > prefix.length && RegExp(r'^\d+$').hasMatch(player.substring(prefix.length));
  }

  static int ballsFromOvers(String text, int bpo) {
    final parts = text.trim().split('.');
    final overs = int.tryParse(parts[0]) ?? 0;
    final balls = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return overs * bpo + balls;
  }

  static List<PlayerStats> compute(List<MatchInput> matches, List<ManualEntry> manual, [StatsFilter filter = const StatsFilter()]) {
    final accs = <String, _Acc>{};
    final codesByName = <String, Set<String>>{};
    for (final m in matches) {
      for (final inn in m.session.innings) {
        for (final t in [inn.setup.battingTeam, inn.setup.bowlingTeam]) {
          for (final p in t.players) {
            if (p.code.isNotEmpty) (codesByName[p.name.trim().toLowerCase()] ??= {}).add(p.code);
          }
        }
      }
    }

    _Acc acc(String name, {String code = '', int time = -1 << 62}) {
      final clean = name.trim();
      final lower = clean.toLowerCase();
      final single = codesByName[lower];
      final joined = code.isNotEmpty ? code : ((single != null && single.length == 1) ? single.first : '');
      final key = joined.isNotEmpty ? joined : lower;
      final a = accs.putIfAbsent(key, () => _Acc(clean, joined)..nameTime = code.isNotEmpty ? time : -1 << 62);
      if (code.isNotEmpty && time > a.nameTime) {
        a.name = clean;
        a.nameTime = time;
      }
      return a;
    }

    final from = filter.fromMillis, to = filter.toMillis, teams = filter.teamNames;
    bool inRange(int t) => (from == null || t >= from) && (to == null || t < to);
    bool teamOk(String team) => teams == null || teams.any((x) => x.trim().toLowerCase() == team.trim().toLowerCase());
    bool counts(String team, String player) => teamOk(team) && (!filter.skipAutoNamed || !isAutoName(team, player));

    for (var i = 0; i < matches.length; i++) {
      final m = matches[i];
      if (!inRange(m.timeMillis)) continue;
      final matchKey = 'm$i';
      final label = ScorecardText.title(m.session);
      for (final rec in m.session.innings) {
        final bat = rec.setup.battingTeam, bowl = rec.setup.bowlingTeam, st = rec.state, bpo = st.rules.ballsPerOver;
        for (final team in [bat, bowl]) {
          for (final p in team.players) {
            if (counts(team.name, p.name)) acc(p.name, code: p.code, time: m.timeMillis).matchKeys.add(matchKey);
          }
        }
        for (final b in st.batterStats.values) {
          final player = bat.playerById(b.playerId);
          if (player == null || !counts(bat.name, player.name)) continue;
          acc(player.name, code: player.code, time: m.timeMillis).batting.add(
              BattingInnings(m.timeMillis, label, bat.name, b.runs, b.ballsFaced, b.fours, b.sixes, b.dismissal == null, m.id));
          final w = b.dismissal;
          final fid = w?.fielderId;
          if (w != null && fid != null) {
            final f = bowl.playerById(fid);
            if (f != null && counts(bowl.name, f.name)) {
              final a = acc(f.name, code: f.code, time: m.timeMillis);
              switch (w.type) {
                case DismissalType.caught:
                  a.catches++;
                case DismissalType.stumped:
                  a.stumpings++;
                case DismissalType.runOut:
                  a.runOuts++;
                default:
                  break;
              }
            }
          }
        }
        for (final b in st.bowlerStats.values) {
          final player = bowl.playerById(b.playerId);
          if (player == null || !counts(bowl.name, player.name)) continue;
          acc(player.name, code: player.code, time: m.timeMillis).bowling.add(
              BowlingSpell(m.timeMillis, label, bowl.name, ballsFromOvers(b.oversText(bpo), bpo), bpo, b.maidens, b.runsConceded, b.wickets, m.id));
        }
      }
    }

    for (final e in manual) {
      if (!inRange(e.timeMillis) || e.playerName.trim().isEmpty) continue;
      if (teams != null && !teamOk(e.teamName)) continue;
      final a = acc(e.playerName);
      final label = e.opponent.trim().isEmpty ? 'Added score' : 'Added: v ${e.opponent}';
      a.matchKeys.add('x${e.id}');
      if (e.batted) a.batting.add(BattingInnings(e.timeMillis, label, e.teamName, e.runs, e.balls, e.fours, e.sixes, e.notOut));
      if (e.bowled) a.bowling.add(BowlingSpell(e.timeMillis, label, e.teamName, e.ballsBowled, 6, e.maidens, e.runsConceded, e.wickets));
    }

    final out = accs.values
        .where((a) => a.matchKeys.isNotEmpty || a.batting.isNotEmpty || a.bowling.isNotEmpty)
        .map((a) => PlayerStats(
              key: a.code.isEmpty ? a.name.toLowerCase() : a.code, name: a.name, batting: a.batting, bowling: a.bowling,
              catches: a.catches, stumpings: a.stumpings, runOuts: a.runOuts, matches: a.matchKeys.length, code: a.code,
            ))
        .toList();
    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }
}

class Leaderboards {
  static List<PlayerStats> batting(List<PlayerStats> p) {
    final l = p.where((x) => x.innings > 0).toList();
    l.sort((a, b) => b.runs != a.runs ? b.runs.compareTo(a.runs) : b.strikeRate.compareTo(a.strikeRate));
    return l;
  }

  static List<PlayerStats> bowling(List<PlayerStats> p) {
    final l = p.where((x) => x.ballsBowled > 0).toList();
    l.sort((a, b) => b.wickets != a.wickets ? b.wickets.compareTo(a.wickets) : (a.economy ?? 1e9).compareTo(b.economy ?? 1e9));
    return l;
  }

  static List<PlayerStats> fielding(List<PlayerStats> p) => (p.where((x) => x.fielding > 0).toList())..sort((a, b) => b.fielding.compareTo(a.fielding));
  static List<PlayerStats> mvp(List<PlayerStats> p) => (p.where((x) => x.mvpPoints > 0).toList())..sort((a, b) => b.mvpPoints.compareTo(a.mvpPoints));
}

class HallEntry {
  const HallEntry(this.title, this.playerName, this.value, this.playerKey);
  final String title, playerName, value, playerKey;
}

class HallOfFame {
  static List<HallEntry> build(List<PlayerStats> players) {
    final out = <HallEntry>[];
    void best(String title, List<PlayerStats> pool, num Function(PlayerStats) score, String Function(PlayerStats) show) {
      if (pool.isEmpty) return;
      var top = pool.first;
      for (final p in pool.skip(1)) {
        if (score(p) > score(top)) top = p;
      }
      out.add(HallEntry(title, top.name, show(top), top.key));
    }

    best('Most runs', players.where((p) => p.runs > 0).toList(), (p) => p.runs, (p) => '${p.runs}');
    best('Highest score', players.where((p) => (p.highScore?.runs ?? 0) > 0).toList(), (p) => p.highScore?.runs ?? 0, (p) => p.highScoreText);
    best('Most sixes', players.where((p) => p.sixes > 0).toList(), (p) => p.sixes, (p) => '${p.sixes}');
    best('Most fours', players.where((p) => p.fours > 0).toList(), (p) => p.fours, (p) => '${p.fours}');
    best('Best strike rate (30+ balls)', players.where((p) => p.ballsFaced >= 30).toList(), (p) => p.strikeRate, (p) => Fmt.sig3(p.strikeRate));
    best('Best batting average (2+ dismissals)', players.where((p) => p.innings - p.notOuts >= 2).toList(), (p) => p.battingAverage ?? 0, (p) => Fmt.sig3(p.battingAverage ?? 0));
    best('Most wickets', players.where((p) => p.wickets > 0).toList(), (p) => p.wickets, (p) => '${p.wickets}');
    best('Best bowling figures', players.where((p) => (p.bestBowling?.wickets ?? 0) > 0).toList(),
        (p) => (p.bestBowling?.wickets ?? 0) * 1000 - (p.bestBowling?.runs ?? 0), (p) => p.bestBowlingText);
    best('Best economy (2+ overs)', players.where((p) => p.ballsBowled >= 12).toList(), (p) => -(p.economy ?? 99.0), (p) => Fmt.two(p.economy ?? 0));
    best('Most catches', players.where((p) => p.catches > 0).toList(), (p) => p.catches, (p) => '${p.catches}');
    best('Most stumpings', players.where((p) => p.stumpings > 0).toList(), (p) => p.stumpings, (p) => '${p.stumpings}');
    best('Most MVP points', players.where((p) => p.mvpPoints > 0).toList(), (p) => p.mvpPoints, (p) => '${p.mvpPoints}');
    return out;
  }
}
