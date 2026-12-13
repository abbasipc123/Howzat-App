import 'match_details.dart';
import 'models.dart';
import 'scoring.dart';

enum MatchStatus { firstInnings, inningsBreak, secondInnings, complete }

sealed class MatchResult {
  const MatchResult();
}

class WonByRuns extends MatchResult {
  const WonByRuns(this.winnerTeamId, this.runs);
  final int winnerTeamId, runs;
}

class WonByWickets extends MatchResult {
  const WonByWickets(this.winnerTeamId, this.wicketsRemaining);
  final int winnerTeamId, wicketsRemaining;
}

class TieResult extends MatchResult {
  const TieResult();
}

class MatchSetup {
  MatchSetup({required this.rules, required this.teamA, required this.teamB, required this.battingFirstTeamId, this.details = const MatchDetails()}) {
    if (teamA.id == teamB.id) throw ArgumentError('The two teams must be different.');
    if (battingFirstTeamId != teamA.id && battingFirstTeamId != teamB.id) {
      throw ArgumentError('The team batting first must be one of the two teams.');
    }
  }
  final MatchRules rules;
  final Team teamA;
  final Team teamB;
  final int battingFirstTeamId;
  final MatchDetails details;

  Team get firstBattingTeam => battingFirstTeamId == teamA.id ? teamA : teamB;
  Team get secondBattingTeam => battingFirstTeamId == teamA.id ? teamB : teamA;

  MatchSetup copyWith({MatchRules? rules, Team? teamA, Team? teamB}) =>
      MatchSetup(rules: rules ?? this.rules, teamA: teamA ?? this.teamA, teamB: teamB ?? this.teamB, battingFirstTeamId: battingFirstTeamId, details: details);

  MatchSetup withAddedPlayer(int teamId, String name) {
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Player name cannot be blank.');
    final Team team;
    if (teamA.id == teamId) {
      team = teamA;
    } else if (teamB.id == teamId) {
      team = teamB;
    } else {
      throw ArgumentError('That team is not in this match.');
    }
    if (team.players.any((p) => p.name.toLowerCase() == clean.toLowerCase())) {
      throw ArgumentError('${team.name} already has a player called $clean.');
    }
    final all = [...teamA.players, ...teamB.players];
    final newId = (all.isEmpty ? 0 : all.map((p) => p.id).reduce((a, b) => a > b ? a : b)) + 1;
    final newCode = team.code.isEmpty ? '' : ShortId.generate(all.map((p) => p.code).toSet());
    final updated = team.copyWith(players: [...team.players, Player(newId, clean, newCode)]);
    final ppt = updated.players.length > rules.playersPerTeam ? updated.players.length : rules.playersPerTeam;
    final newRules = rules.copyWith(playersPerTeam: ppt);
    return team.id == teamA.id ? copyWith(rules: newRules, teamA: updated) : copyWith(rules: newRules, teamB: updated);
  }
}

class InningsRecord {
  const InningsRecord(this.setup, this.events, this.state);
  final InningsSetup setup;
  final List<ScoringEvent> events;
  final InningsState state;
  InningsRecord copyWith({InningsSetup? setup, List<ScoringEvent>? events, InningsState? state}) =>
      InningsRecord(setup ?? this.setup, events ?? this.events, state ?? this.state);
}

sealed class SessionResult {
  const SessionResult();
}

class SessionApplied extends SessionResult {
  const SessionApplied(this.session);
  final MatchSession session;
}

class SessionRejected extends SessionResult {
  const SessionRejected(this.reason);
  final String reason;
}

String _msg(Object e) => e is ArgumentError ? '${e.message}' : e.toString();

/// Immutable match. Every action returns a new session or a rejection.
class MatchSession {
  MatchSession(this.setup, this.innings) {
    if (innings.isEmpty || innings.length > 2) throw ArgumentError('A match has one or two innings.');
  }
  final MatchSetup setup;
  final List<InningsRecord> innings;

  InningsRecord get currentInnings => innings.last;
  InningsState get currentState => currentInnings.state;
  int? get target => innings.length == 2 ? innings[1].setup.target : null;

  MatchStatus get status {
    if (innings.length == 1 && !innings[0].state.isComplete) return MatchStatus.firstInnings;
    if (innings.length == 1) return MatchStatus.inningsBreak;
    if (!innings[1].state.isComplete) return MatchStatus.secondInnings;
    return MatchStatus.complete;
  }

  MatchResult? get result {
    if (status != MatchStatus.complete) return null;
    final first = innings[0].state;
    final second = innings[1].state;
    if (second.totalRuns > first.totalRuns) {
      return WonByWickets(innings[1].setup.battingTeam.id, second.maxWickets - second.wickets);
    }
    if (second.totalRuns == first.totalRuns) return const TieResult();
    return WonByRuns(innings[0].setup.battingTeam.id, first.totalRuns - second.totalRuns);
  }

  String _teamName(int id) => setup.teamA.id == id ? setup.teamA.name : setup.teamB.name;

  String? resultText() {
    final r = result;
    return switch (r) {
      null => null,
      WonByRuns(:final winnerTeamId, :final runs) => '${_teamName(winnerTeamId)} won by $runs ${runs == 1 ? 'run' : 'runs'}',
      WonByWickets(:final winnerTeamId, :final wicketsRemaining) =>
        '${_teamName(winnerTeamId)} won by $wicketsRemaining ${wicketsRemaining == 1 ? 'wicket' : 'wickets'}',
      TieResult() => 'Match tied',
    };
  }

  SessionResult addPlayerToSecondBattingTeam(String name) {
    if (status != MatchStatus.inningsBreak) return const SessionRejected('Players can only be added at the innings break.');
    try {
      return SessionApplied(MatchSession(setup.withAddedPlayer(setup.secondBattingTeam.id, name), innings));
    } on ArgumentError catch (e) {
      return SessionRejected(_msg(e));
    }
  }

  SessionResult addPlayerDuringMatch(int teamId, String name) {
    if (status == MatchStatus.inningsBreak || status == MatchStatus.complete) {
      return const SessionRejected('Players can only be added while an innings is in progress.');
    }
    try {
      final updated = setup.withAddedPlayer(teamId, name);
      final cur = currentInnings;
      Team teamFor(int id) {
        if (id == updated.teamA.id) return updated.teamA;
        if (id == updated.teamB.id) return updated.teamB;
        throw ArgumentError('That team is not in this match.');
      }

      final newSetup = cur.setup.copyWith(
        rules: updated.rules,
        battingTeam: teamFor(cur.setup.battingTeam.id),
        bowlingTeam: teamFor(cur.setup.bowlingTeam.id),
      );
      final replay = ScoringEngine.replay(newSetup, cur.events);
      return switch (replay) {
        Rejected(:final reason) => SessionRejected(reason),
        Applied(:final state) => SessionApplied(MatchSession(updated, [...innings.sublist(0, innings.length - 1), cur.copyWith(setup: newSetup, state: state)])),
      };
    } on ArgumentError catch (e) {
      return SessionRejected(_msg(e));
    }
  }

  SessionResult record(ScoringEvent event) {
    if (status == MatchStatus.inningsBreak) return const SessionRejected('The first innings is over. Start the second innings.');
    if (status == MatchStatus.complete) return const SessionRejected('The match is finished.');
    final cur = currentInnings;
    return switch (ScoringEngine.apply(cur.state, event)) {
      Rejected(:final reason) => SessionRejected(reason),
      Applied(:final state) => SessionApplied(_withCurrent(cur.copyWith(events: [...cur.events, event], state: state))),
    };
  }

  SessionResult undo() {
    final cur = currentInnings;
    if (cur.events.isEmpty) {
      return innings.length == 2
          ? SessionApplied(MatchSession(setup, innings.sublist(0, innings.length - 1)))
          : const SessionRejected('Nothing to undo.');
    }
    var remaining = cur.events.sublist(0, cur.events.length - 1);
    final last = cur.events.last;
    bool lastIsWicketBall(List<ScoringEvent> l) => l.isNotEmpty && l.last is BallBowled && (l.last as BallBowled).delivery.wicket != null;

    if (last is NewBowlerSelected) {
      while (remaining.isNotEmpty && remaining.last is NewBatterArrived) {
        remaining = remaining.sublist(0, remaining.length - 1);
      }
      if (remaining.isNotEmpty && remaining.last is BallBowled) {
        remaining = remaining.sublist(0, remaining.length - 1);
      }
    } else if (last is NewBatterArrived) {
      while (remaining.isNotEmpty && remaining.last is NewBatterArrived) {
        remaining = remaining.sublist(0, remaining.length - 1);
      }
      if (lastIsWicketBall(remaining)) remaining = remaining.sublist(0, remaining.length - 1);
    } else if (cur.state.needsNewBatter) {
      if (lastIsWicketBall(remaining)) remaining = remaining.sublist(0, remaining.length - 1);
    }
    return _rebuildCurrent(remaining);
  }

  SessionResult replaceEvent(int index, ScoringEvent e) {
    final events = currentInnings.events;
    if (index < 0 || index >= events.length) return SessionRejected('There is no event number ${index + 1}.');
    final copy = [...events]..[index] = e;
    return _rebuildCurrent(copy);
  }

  SessionResult removeEvent(int index) {
    final events = currentInnings.events;
    if (index < 0 || index >= events.length) return SessionRejected('There is no event number ${index + 1}.');
    final copy = [...events]..removeAt(index);
    return _rebuildCurrent(copy);
  }

  SessionResult startSecondInnings(int striker, int nonStriker, int bowler) {
    if (status != MatchStatus.inningsBreak) {
      return const SessionRejected('The second innings can only start after the first innings is finished.');
    }
    try {
      final s = InningsSetup(
        rules: setup.rules,
        battingTeam: setup.secondBattingTeam,
        bowlingTeam: setup.firstBattingTeam,
        openingStrikerId: striker,
        openingNonStrikerId: nonStriker,
        openingBowlerId: bowler,
        target: innings[0].state.totalRuns + 1,
      );
      return SessionApplied(MatchSession(setup, [...innings, InningsRecord(s, const [], ScoringEngine.startInnings(s))]));
    } on ArgumentError catch (e) {
      return SessionRejected(_msg(e));
    }
  }

  SessionResult _rebuildCurrent(List<ScoringEvent> events) {
    final cur = currentInnings;
    return switch (ScoringEngine.replay(cur.setup, events)) {
      Rejected(:final reason) => SessionRejected(reason),
      Applied(:final state) => SessionApplied(_withCurrent(InningsRecord(cur.setup, events, state))),
    };
  }

  MatchSession _withCurrent(InningsRecord r) => MatchSession(setup, [...innings.sublist(0, innings.length - 1), r]);

  static SessionResult start(MatchSetup setup, int striker, int nonStriker, int bowler) {
    try {
      final s = InningsSetup(
        rules: setup.rules,
        battingTeam: setup.firstBattingTeam,
        bowlingTeam: setup.secondBattingTeam,
        openingStrikerId: striker,
        openingNonStrikerId: nonStriker,
        openingBowlerId: bowler,
      );
      return SessionApplied(MatchSession(setup, [InningsRecord(s, const [], ScoringEngine.startInnings(s))]));
    } on ArgumentError catch (e) {
      return SessionRejected(_msg(e));
    }
  }
}
