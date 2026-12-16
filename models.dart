import 'dart:math';

/// Wire names match the Kotlin enums exactly - they are written into saved/synced matches.
enum ExtraType {
  none('NONE'),
  wide('WIDE'),
  noBall('NO_BALL'),
  bye('BYE'),
  legBye('LEG_BYE'),
  noBallBye('NO_BALL_BYE'),
  noBallLegBye('NO_BALL_LEG_BYE');

  const ExtraType(this.wire);
  final String wire;
  bool get isLegalBall => this == none || this == bye || this == legBye;
  bool get isNoBall => this == noBall || this == noBallBye || this == noBallLegBye;
  static ExtraType fromWire(String s) => ExtraType.values.firstWhere((e) => e.wire == s, orElse: () => throw FormatException('Unknown extra $s'));
}

enum DismissalType {
  bowled('BOWLED', true, false, 'Bowled'),
  caught('CAUGHT', true, false, 'Caught'),
  lbw('LBW', true, false, 'LBW'),
  stumped('STUMPED', true, false, 'Stumped'),
  hitWicket('HIT_WICKET', true, false, 'Hit wicket'),
  runOut('RUN_OUT', false, true, 'Run out'),
  obstructingTheField('OBSTRUCTING_THE_FIELD', false, true, 'Obstructing the field'),
  hitBallTwice('HIT_BALL_TWICE', false, false, 'Hit the ball twice');

  const DismissalType(this.wire, this.creditedToBowler, this.canInvolveNonStriker, this.label);
  final String wire;
  final bool creditedToBowler;
  final bool canInvolveNonStriker;
  final String label;
  bool get takesFielder => this == caught || this == stumped || this == runOut;
  bool get needsDetails => takesFielder || canInvolveNonStriker;
  static DismissalType fromWire(String s) => DismissalType.values.firstWhere((e) => e.wire == s, orElse: () => throw FormatException('Unknown dismissal $s'));
}

class Wicket {
  const Wicket(this.type, this.batterOutId, [this.fielderId]);
  final DismissalType type;
  final int batterOutId;
  final int? fielderId;
}

class Delivery {
  const Delivery({this.extra = ExtraType.none, this.runsOffBat = 0, this.extraRuns = 0, this.isBoundary = false, this.wicket});
  final ExtraType extra;
  final int runsOffBat;
  final int extraRuns;
  final bool isBoundary;
  final Wicket? wicket;
}

class MatchRules {
  MatchRules({
    required this.oversPerInnings,
    this.playersPerTeam = 11,
    this.ballsPerOver = 6,
    this.widePenaltyRuns = 1,
    this.noBallPenaltyRuns = 1,
    this.freeHitAfterNoBall = false,
    this.maxOversPerBowler,
    this.lastBatterCanBatAlone = false,
    this.maxWicketsOverride,
  }) {
    if (oversPerInnings < 1) throw ArgumentError('A match needs at least 1 over per innings.');
    if (playersPerTeam < 2) throw ArgumentError('A team needs at least 2 players.');
    if (ballsPerOver < 1) throw ArgumentError('An over needs at least 1 ball.');
    if (widePenaltyRuns < 0) throw ArgumentError('Wide penalty cannot be negative.');
    if (noBallPenaltyRuns < 0) throw ArgumentError('No-ball penalty cannot be negative.');
    if (maxOversPerBowler != null && maxOversPerBowler! < 1) throw ArgumentError('Max overs per bowler must be at least 1 (or not set).');
    if (maxWicketsOverride != null && maxWicketsOverride! < 1) throw ArgumentError('Wickets to end an innings must be at least 1 (or automatic).');
  }

  final int oversPerInnings;
  final int playersPerTeam;
  final int ballsPerOver;
  final int widePenaltyRuns;
  final int noBallPenaltyRuns;
  final bool freeHitAfterNoBall;
  final int? maxOversPerBowler;
  final bool lastBatterCanBatAlone;
  final int? maxWicketsOverride;

  int get maxBallsPerInnings => oversPerInnings * ballsPerOver;
  int get bowlerOverLimit => maxOversPerBowler ?? max(1, oversPerInnings ~/ 5);
  int get maxWickets => maxWicketsFor(playersPerTeam);

  int maxWicketsFor(int teamSize) {
    final available = lastBatterCanBatAlone ? teamSize : teamSize - 1;
    return maxWicketsOverride == null ? available : min(maxWicketsOverride!, available);
  }

  MatchRules copyWith({int? playersPerTeam}) => MatchRules(
        oversPerInnings: oversPerInnings,
        playersPerTeam: playersPerTeam ?? this.playersPerTeam,
        ballsPerOver: ballsPerOver,
        widePenaltyRuns: widePenaltyRuns,
        noBallPenaltyRuns: noBallPenaltyRuns,
        freeHitAfterNoBall: freeHitAfterNoBall,
        maxOversPerBowler: maxOversPerBowler,
        lastBatterCanBatAlone: lastBatterCanBatAlone,
        maxWicketsOverride: maxWicketsOverride,
      );
}

/// 7-character ids, same alphabet as the Kotlin app.
class ShortId {
  static const length = 7;
  static const _alphabet = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
  static final _rnd = Random.secure();

  static String generate([Set<String> taken = const {}]) {
    while (true) {
      final c = List.generate(length, (_) => _alphabet[_rnd.nextInt(_alphabet.length)]).join();
      if (!taken.contains(c)) return c;
    }
  }

  static String normalize(String text) => text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  static bool looksLikeId(String text) {
    final n = normalize(text);
    return n.length >= 6 && n.length <= length && n.split('').every(_alphabet.contains);
  }
}

class Player {
  const Player(this.id, this.name, [this.code = '']);
  final int id;
  final String name;
  final String code;
}

class Team {
  Team(this.id, this.name, this.players, [this.code = '']) {
    if (players.map((p) => p.id).toSet().length != players.length) {
      throw ArgumentError('Every player in a team needs a different id.');
    }
  }
  final int id;
  final String name;
  final List<Player> players;
  final String code;

  Player? playerById(int pid) {
    for (final p in players) {
      if (p.id == pid) return p;
    }
    return null;
  }

  Team copyWith({List<Player>? players}) => Team(id, name, players ?? this.players, code);
}

class BatterStats {
  const BatterStats(this.playerId, {this.runs = 0, this.ballsFaced = 0, this.fours = 0, this.sixes = 0, this.dismissal, this.dismissedByBowlerId});
  final int playerId;
  final int runs;
  final int ballsFaced;
  final int fours;
  final int sixes;
  final Wicket? dismissal;
  final int? dismissedByBowlerId;
  bool get isOut => dismissal != null;
  double get strikeRate => ballsFaced == 0 ? 0 : runs * 100 / ballsFaced;

  BatterStats copyWith({int? runs, int? ballsFaced, int? fours, int? sixes, Wicket? dismissal, int? dismissedByBowlerId}) => BatterStats(
        playerId,
        runs: runs ?? this.runs,
        ballsFaced: ballsFaced ?? this.ballsFaced,
        fours: fours ?? this.fours,
        sixes: sixes ?? this.sixes,
        dismissal: dismissal ?? this.dismissal,
        dismissedByBowlerId: dismissedByBowlerId ?? this.dismissedByBowlerId,
      );
}

class BowlerStats {
  const BowlerStats(this.playerId, {this.legalBalls = 0, this.maidens = 0, this.runsConceded = 0, this.wickets = 0, this.widesBowled = 0, this.noBallsBowled = 0});
  final int playerId;
  final int legalBalls;
  final int maidens;
  final int runsConceded;
  final int wickets;
  final int widesBowled;
  final int noBallsBowled;

  String oversText(int ballsPerOver) => '${legalBalls ~/ ballsPerOver}.${legalBalls % ballsPerOver}';
  double economy(int ballsPerOver) => legalBalls == 0 ? 0 : runsConceded * ballsPerOver / legalBalls;

  BowlerStats copyWith({int? legalBalls, int? maidens, int? runsConceded, int? wickets, int? widesBowled, int? noBallsBowled}) => BowlerStats(
        playerId,
        legalBalls: legalBalls ?? this.legalBalls,
        maidens: maidens ?? this.maidens,
        runsConceded: runsConceded ?? this.runsConceded,
        wickets: wickets ?? this.wickets,
        widesBowled: widesBowled ?? this.widesBowled,
        noBallsBowled: noBallsBowled ?? this.noBallsBowled,
      );
}

class Extras {
  const Extras({this.wides = 0, this.noBalls = 0, this.byes = 0, this.legByes = 0, this.penalty = 0});
  final int wides, noBalls, byes, legByes, penalty;
  int get total => wides + noBalls + byes + legByes + penalty;
  Extras copyWith({int? wides, int? noBalls, int? byes, int? legByes}) =>
      Extras(wides: wides ?? this.wides, noBalls: noBalls ?? this.noBalls, byes: byes ?? this.byes, legByes: legByes ?? this.legByes, penalty: penalty);
}

class FallOfWicket {
  const FallOfWicket(this.wicketNumber, this.teamRuns, this.batterOutId, this.legalBallsBowled);
  final int wicketNumber, teamRuns, batterOutId, legalBallsBowled;
}
