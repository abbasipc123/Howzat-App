class TournamentTeam {
  const TournamentTeam(this.id, this.name);
  final String id, name;
}

class Stage {
  static const league = 'League';
  static const semi1 = 'Semi-final 1';
  static const semi2 = 'Semi-final 2';
  static const finalMatch = 'Final';
}

class Fixture {
  const Fixture({
    required this.number,
    required this.teamAId,
    required this.teamBId,
    this.matchId,
    this.stage = Stage.league,
    this.noResult = false,
    this.winnerOverride,
    this.scheduledDate = '',
    this.scheduledTime = '',
    this.venue = '',
  });
  final int number;
  final String teamAId, teamBId;
  final String? matchId;
  final String stage;
  final bool noResult;
  final String? winnerOverride;
  final String scheduledDate, scheduledTime, venue;
}

class TableAdjustment {
  const TableAdjustment(this.points, [this.netRunRate]);
  final int points;
  final double? netRunRate;
}

class Tournament {
  const Tournament({
    required this.id,
    required this.name,
    required this.overs,
    required this.freeHit,
    required this.teams,
    required this.fixtures,
    this.adjustments = const {},
    this.venue = '',
    this.startDate = '',
    this.endDate = '',
    this.ballsPerOver = 6,
    this.widePenaltyRuns = 1,
    this.noBallPenaltyRuns = 1,
    this.playersPerTeam = 11,
    this.lastBatterCanBatAlone = false,
    this.wicketsPerInnings = 0,
    this.juniorMatch = false,
    this.format = 'Round robin',
    this.groups = const [],
  });
  final String id, name;
  final int overs;
  final bool freeHit;
  final List<TournamentTeam> teams;
  final List<Fixture> fixtures;
  final Map<String, TableAdjustment> adjustments;
  final String venue, startDate, endDate;
  final int ballsPerOver, widePenaltyRuns, noBallPenaltyRuns, playersPerTeam;
  final bool lastBatterCanBatAlone;
  final int wicketsPerInnings;
  final bool juniorMatch;
  final String format;

  /// Pools: the team ids in each group. Empty when the tournament has one table.
  final List<List<String>> groups;

  static const maxGroups = 4;
  static String groupName(int i) => 'Group ${String.fromCharCode(65 + i)}';
  bool get hasGroups => groups.length > 1;
  int groupOf(String teamId) => groups.indexWhere((g) => g.contains(teamId));

  /// Firestore cannot hold a list inside a list, so each group is wrapped in a map.
  List<Map<String, dynamic>> get groupMaps => [for (final g in groups) {'teamIds': g}];
  static List<List<String>> groupsFrom(Object? v) => [
        if (v is List)
          for (final g in v)
            if (g is Map && g['teamIds'] is List) [for (final id in g['teamIds'] as List) '$id'],
      ];
}

class Club {
  const Club(this.id, this.name, this.teamNames);
  final String id, name;
  final List<String> teamNames;
}

class ManualEntry {
  const ManualEntry({
    required this.id,
    required this.playerName,
    required this.teamName,
    required this.opponent,
    required this.timeMillis,
    required this.batted,
    required this.runs,
    required this.balls,
    required this.fours,
    required this.sixes,
    required this.notOut,
    required this.bowled,
    required this.ballsBowled,
    required this.maidens,
    required this.runsConceded,
    required this.wickets,
  });
  final String id, playerName, teamName, opponent;
  final int timeMillis;
  final bool batted, notOut, bowled;
  final int runs, balls, fours, sixes, ballsBowled, maidens, runsConceded, wickets;
}

class RegisteredTeam {
  const RegisteredTeam(this.id, this.name, this.players, {this.code = '', this.playerCodes = const []});
  final String id, name;
  final List<String> players;
  final String code;
  final List<String> playerCodes;

  static const importedPrefix = 'pub-';
  String playerCode(int i) => i < playerCodes.length ? playerCodes[i] : '';
  bool get isImported => id.startsWith(importedPrefix);
  bool get needsCodes => code.isEmpty || List.generate(players.length, (i) => i).any((i) => playerCode(i).isEmpty);
}
