import 'models.dart';

sealed class ScoringEvent {
  const ScoringEvent();
}

class BallBowled extends ScoringEvent {
  const BallBowled(this.delivery);
  final Delivery delivery;
}

class NewBatterArrived extends ScoringEvent {
  const NewBatterArrived(this.playerId);
  final int playerId;
}

class NewBowlerSelected extends ScoringEvent {
  const NewBowlerSelected(this.playerId);
  final int playerId;
}

sealed class ScoringResult {
  const ScoringResult();
}

class Applied extends ScoringResult {
  const Applied(this.state);
  final InningsState state;
}

class Rejected extends ScoringResult {
  const Rejected(this.reason);
  final String reason;
}

class InningsSetup {
  InningsSetup({
    required this.rules,
    required this.battingTeam,
    required this.bowlingTeam,
    required this.openingStrikerId,
    required this.openingNonStrikerId,
    required this.openingBowlerId,
    this.target,
  }) {
    if (battingTeam.players.length < 2) throw ArgumentError('The batting team needs at least 2 players.');
    if (bowlingTeam.players.length < 2) {
      throw ArgumentError('The bowling team needs at least 2 players, so bowlers can change after each over.');
    }
    if (openingStrikerId == openingNonStrikerId) throw ArgumentError('The two opening batters must be different players.');
    if (battingTeam.playerById(openingStrikerId) == null) throw ArgumentError('The opening striker must be in the batting team.');
    if (battingTeam.playerById(openingNonStrikerId) == null) throw ArgumentError('The opening non-striker must be in the batting team.');
    if (bowlingTeam.playerById(openingBowlerId) == null) throw ArgumentError('The opening bowler must be in the bowling team.');
    if (target != null && target! < 1) throw ArgumentError('The target must be at least 1.');
  }
  final MatchRules rules;
  final Team battingTeam;
  final Team bowlingTeam;
  final int openingStrikerId;
  final int openingNonStrikerId;
  final int openingBowlerId;
  final int? target;

  InningsSetup copyWith({MatchRules? rules, Team? battingTeam, Team? bowlingTeam}) => InningsSetup(
        rules: rules ?? this.rules,
        battingTeam: battingTeam ?? this.battingTeam,
        bowlingTeam: bowlingTeam ?? this.bowlingTeam,
        openingStrikerId: openingStrikerId,
        openingNonStrikerId: openingNonStrikerId,
        openingBowlerId: openingBowlerId,
        target: target,
      );
}

enum InningsStatus { inProgress, allOut, oversComplete, targetReached }

const _keep = Object();

class InningsState {
  const InningsState({
    required this.setup,
    required this.strikerId,
    required this.nonStrikerId,
    required this.bowlerId,
    required this.batterStats,
    required this.bowlerStats,
    this.totalRuns = 0,
    this.wickets = 0,
    this.legalBalls = 0,
    this.extras = const Extras(),
    this.lastOverBowlerId,
    this.currentOverRunsConceded = 0,
    this.isFreeHit = false,
    this.fallOfWickets = const [],
  });

  final InningsSetup setup;
  final int? strikerId;
  final int? nonStrikerId;
  final int? bowlerId;
  final Map<int, BatterStats> batterStats;
  final Map<int, BowlerStats> bowlerStats;
  final int totalRuns;
  final int wickets;
  final int legalBalls;
  final Extras extras;
  final int? lastOverBowlerId;
  final int currentOverRunsConceded;
  final bool isFreeHit;
  final List<FallOfWicket> fallOfWickets;

  MatchRules get rules => setup.rules;
  int get maxWickets => rules.maxWicketsFor(setup.battingTeam.players.length);

  InningsStatus get status {
    final t = setup.target;
    if (t != null && totalRuns >= t) return InningsStatus.targetReached;
    if (wickets >= maxWickets) return InningsStatus.allOut;
    if (legalBalls >= rules.maxBallsPerInnings) return InningsStatus.oversComplete;
    return InningsStatus.inProgress;
  }

  bool get isComplete => status != InningsStatus.inProgress;
  List<int> get unusedBatterIds => setup.battingTeam.players.map((p) => p.id).where((id) => !batterStats.containsKey(id)).toList();
  bool get needsNewBatter => !isComplete && (strikerId == null || nonStrikerId == null) && unusedBatterIds.isNotEmpty;
  bool get needsNewBowler => !isComplete && bowlerId == null;
  String get oversText => '${legalBalls ~/ rules.ballsPerOver}.${legalBalls % rules.ballsPerOver}';
  double get runRate => legalBalls == 0 ? 0 : totalRuns * rules.ballsPerOver / legalBalls;

  /// Nullable fields use a sentinel so they can be set to null on purpose.
  InningsState copyWith({
    Object? strikerId = _keep,
    Object? nonStrikerId = _keep,
    Object? bowlerId = _keep,
    Map<int, BatterStats>? batterStats,
    Map<int, BowlerStats>? bowlerStats,
    int? totalRuns,
    int? wickets,
    int? legalBalls,
    Extras? extras,
    Object? lastOverBowlerId = _keep,
    int? currentOverRunsConceded,
    bool? isFreeHit,
    List<FallOfWicket>? fallOfWickets,
  }) =>
      InningsState(
        setup: setup,
        strikerId: identical(strikerId, _keep) ? this.strikerId : strikerId as int?,
        nonStrikerId: identical(nonStrikerId, _keep) ? this.nonStrikerId : nonStrikerId as int?,
        bowlerId: identical(bowlerId, _keep) ? this.bowlerId : bowlerId as int?,
        batterStats: batterStats ?? this.batterStats,
        bowlerStats: bowlerStats ?? this.bowlerStats,
        totalRuns: totalRuns ?? this.totalRuns,
        wickets: wickets ?? this.wickets,
        legalBalls: legalBalls ?? this.legalBalls,
        extras: extras ?? this.extras,
        lastOverBowlerId: identical(lastOverBowlerId, _keep) ? this.lastOverBowlerId : lastOverBowlerId as int?,
        currentOverRunsConceded: currentOverRunsConceded ?? this.currentOverRunsConceded,
        isFreeHit: isFreeHit ?? this.isFreeHit,
        fallOfWickets: fallOfWickets ?? this.fallOfWickets,
      );
}

/// The cricket rules. A direct port of ScoringEngine.kt - same checks, same messages.
class ScoringEngine {
  static const _protectedBall = {DismissalType.runOut, DismissalType.obstructingTheField, DismissalType.hitBallTwice};
  static const _onWide = {DismissalType.stumped, DismissalType.hitWicket, DismissalType.runOut, DismissalType.obstructingTheField};

  static InningsState startInnings(InningsSetup s) => InningsState(
        setup: s,
        strikerId: s.openingStrikerId,
        nonStrikerId: s.openingNonStrikerId,
        bowlerId: s.openingBowlerId,
        batterStats: {
          s.openingStrikerId: BatterStats(s.openingStrikerId),
          s.openingNonStrikerId: BatterStats(s.openingNonStrikerId),
        },
        bowlerStats: {s.openingBowlerId: BowlerStats(s.openingBowlerId)},
      );

  static ScoringResult apply(InningsState state, ScoringEvent e) => switch (e) {
        BallBowled(:final delivery) => _applyBall(state, delivery),
        NewBatterArrived(:final playerId) => _applyNewBatter(state, playerId),
        NewBowlerSelected(:final playerId) => _applyNewBowler(state, playerId),
      };

  static ScoringResult replay(InningsSetup setup, List<ScoringEvent> events) {
    var state = startInnings(setup);
    for (var i = 0; i < events.length; i++) {
      final r = apply(state, events[i]);
      switch (r) {
        case Applied(state: final st):
          state = st;
        case Rejected(:final reason):
          return Rejected('Event ${i + 1}: $reason');
      }
    }
    return Applied(state);
  }

  static ScoringResult _applyNewBatter(InningsState s, int playerId) {
    if (s.isComplete) return const Rejected('The innings is already finished.');
    if (!s.needsNewBatter) return const Rejected('No new batter is needed right now.');
    final player = s.setup.battingTeam.playerById(playerId);
    if (player == null) return const Rejected('That player is not in the batting team.');
    if (s.batterStats.containsKey(playerId)) return Rejected('${player.name} has already batted.');
    return Applied(s.copyWith(
      strikerId: s.strikerId ?? playerId,
      nonStrikerId: s.nonStrikerId ?? playerId,
      batterStats: {...s.batterStats, playerId: BatterStats(playerId)},
    ));
  }

  static ScoringResult _applyNewBowler(InningsState s, int playerId) {
    if (s.isComplete) return const Rejected('The innings is already finished.');
    if (!s.needsNewBowler) return const Rejected('A new bowler can only be chosen at the start of an over.');
    final player = s.setup.bowlingTeam.playerById(playerId);
    if (player == null) return const Rejected('That player is not in the bowling team.');
    if (playerId == s.lastOverBowlerId) return Rejected('${player.name} bowled the last over and cannot bowl two overs in a row.');
    final maxOvers = s.rules.bowlerOverLimit;
    final already = s.bowlerStats[playerId]?.legalBalls ?? 0;
    if (already >= maxOvers * s.rules.ballsPerOver) return Rejected('${player.name} has already bowled the maximum of $maxOvers overs.');
    return Applied(s.copyWith(
      bowlerId: playerId,
      bowlerStats: {...s.bowlerStats, playerId: s.bowlerStats[playerId] ?? BowlerStats(playerId)},
    ));
  }

  static ScoringResult _applyBall(InningsState s, Delivery d) {
    if (s.isComplete) return const Rejected('The innings is already finished.');
    if (s.needsNewBatter) return const Rejected('Choose the new batter before the next ball.');
    if (s.needsNewBowler) return const Rejected('Choose the bowler before the next ball.');
    final strikerId = s.strikerId;
    if (strikerId == null) return const Rejected('There is no batter on strike.');
    final bowlerId = s.bowlerId;
    if (bowlerId == null) return const Rejected('There is no bowler selected.');

    final problem = _validate(s, d);
    if (problem != null) return Rejected(problem);

    final rules = s.rules;
    final isLegal = d.extra.isLegalBall;
    final isNoBall = d.extra.isNoBall;
    final isWide = d.extra == ExtraType.wide;
    final wicket = d.wicket;

    final penalty = isWide ? rules.widePenaltyRuns : (isNoBall ? rules.noBallPenaltyRuns : 0);
    final totalRuns = s.totalRuns + d.runsOffBat + penalty + d.extraRuns;
    final legalBalls = s.legalBalls + (isLegal ? 1 : 0);
    final bowlerConceded = d.runsOffBat + penalty + (isWide ? d.extraRuns : 0);

    final extras = s.extras.copyWith(
      wides: s.extras.wides + (isWide ? penalty + d.extraRuns : 0),
      noBalls: s.extras.noBalls + (isNoBall ? penalty : 0),
      byes: s.extras.byes + ((d.extra == ExtraType.bye || d.extra == ExtraType.noBallBye) ? d.extraRuns : 0),
      legByes: s.extras.legByes + ((d.extra == ExtraType.legBye || d.extra == ExtraType.noBallLegBye) ? d.extraRuns : 0),
    );

    final before = s.batterStats[strikerId]!;
    final isBatBoundary = d.isBoundary && (d.extra == ExtraType.none || d.extra == ExtraType.noBall);
    final after = before.copyWith(
      runs: before.runs + d.runsOffBat,
      ballsFaced: before.ballsFaced + (isWide ? 0 : 1),
      fours: before.fours + ((isBatBoundary && d.runsOffBat == 4) ? 1 : 0),
      sixes: before.sixes + ((isBatBoundary && d.runsOffBat == 6) ? 1 : 0),
    );
    var batters = {...s.batterStats, strikerId: after};

    int? strikerSlot = s.strikerId;
    int? nonStrikerSlot = s.nonStrikerId;
    final runsRun = d.isBoundary ? 0 : d.runsOffBat + d.extraRuns;
    if (runsRun % 2 == 1 && nonStrikerSlot != null) {
      final t = strikerSlot;
      strikerSlot = nonStrikerSlot;
      nonStrikerSlot = t;
    }

    var wickets = s.wickets;
    var fow = s.fallOfWickets;
    if (wicket != null) {
      wickets += 1;
      final out = batters[wicket.batterOutId]!;
      batters = {...batters, wicket.batterOutId: out.copyWith(dismissal: wicket, dismissedByBowlerId: bowlerId)};
      if (strikerSlot == wicket.batterOutId) {
        strikerSlot = null;
      } else {
        nonStrikerSlot = null;
      }
      fow = [...fow, FallOfWicket(wickets, totalRuns, wicket.batterOutId, legalBalls)];
    }

    final b0 = s.bowlerStats[bowlerId]!;
    var bowlerAfter = b0.copyWith(
      legalBalls: b0.legalBalls + (isLegal ? 1 : 0),
      runsConceded: b0.runsConceded + bowlerConceded,
      wickets: b0.wickets + ((wicket != null && wicket.type.creditedToBowler) ? 1 : 0),
      widesBowled: b0.widesBowled + (isWide ? 1 : 0),
      noBallsBowled: b0.noBallsBowled + (isNoBall ? 1 : 0),
    );

    var overRuns = s.currentOverRunsConceded + bowlerConceded;
    var lastOver = s.lastOverBowlerId;
    int? nextBowler = bowlerId;
    final overComplete = isLegal && legalBalls % rules.ballsPerOver == 0;
    if (overComplete) {
      if (overRuns == 0) bowlerAfter = bowlerAfter.copyWith(maidens: bowlerAfter.maidens + 1);
      overRuns = 0;
      lastOver = bowlerId;
      nextBowler = null;
      final t = strikerSlot;
      strikerSlot = nonStrikerSlot;
      nonStrikerSlot = t;
    }

    final someoneStillToBat = s.setup.battingTeam.players.any((p) => !batters.containsKey(p.id));
    if (!someoneStillToBat && ((strikerSlot == null) != (nonStrikerSlot == null))) {
      strikerSlot = strikerSlot ?? nonStrikerSlot;
      nonStrikerSlot = null;
    }

    final nextFreeHit = (isNoBall && rules.freeHitAfterNoBall) ? true : (isLegal ? false : s.isFreeHit);

    return Applied(s.copyWith(
      strikerId: strikerSlot,
      nonStrikerId: nonStrikerSlot,
      bowlerId: nextBowler,
      batterStats: batters,
      bowlerStats: {...s.bowlerStats, bowlerId: bowlerAfter},
      totalRuns: totalRuns,
      wickets: wickets,
      legalBalls: legalBalls,
      extras: extras,
      lastOverBowlerId: lastOver,
      currentOverRunsConceded: overRuns,
      isFreeHit: nextFreeHit,
      fallOfWickets: fow,
    ));
  }

  static String? _validate(InningsState s, Delivery d) {
    if (d.runsOffBat < 0 || d.extraRuns < 0) return 'Runs cannot be negative.';
    switch (d.extra) {
      case ExtraType.none:
        if (d.extraRuns != 0) return 'A normal ball cannot have extra runs.';
      case ExtraType.wide:
        if (d.runsOffBat != 0) return 'A wide cannot have runs off the bat.';
      case ExtraType.noBall:
        if (d.extraRuns != 0) return 'Byes or leg-byes on a no-ball must use the no-ball bye / leg-bye type.';
      case ExtraType.bye || ExtraType.legBye || ExtraType.noBallBye || ExtraType.noBallLegBye:
        if (d.runsOffBat != 0) return 'Byes and leg-byes cannot have runs off the bat.';
        if (d.extraRuns < 1) return 'Byes and leg-byes need at least 1 run.';
    }
    if (d.isBoundary) {
      if (d.runsOffBat + d.extraRuns < 4) return 'A boundary must be worth at least 4 runs.';
      if (d.wicket != null) return 'A boundary and a wicket cannot happen on the same ball.';
    }
    final w = d.wicket;
    if (w != null) {
      final atCrease = w.batterOutId == s.strikerId || w.batterOutId == s.nonStrikerId;
      if (!atCrease) return 'The batter who is out must be one of the two batters at the crease.';
      final protectedBall = d.extra.isNoBall || s.isFreeHit;
      final Set<DismissalType> allowed = protectedBall
          ? _protectedBall
          : (d.extra == ExtraType.wide ? _onWide : DismissalType.values.toSet());
      if (!allowed.contains(w.type)) {
        return protectedBall
            ? 'On a no-ball or free hit the batter can only be run out, obstruct the field or hit the ball twice.'
            : 'That dismissal is not possible off a wide.';
      }
      if (!w.type.canInvolveNonStriker && w.batterOutId != s.strikerId) return 'Only the batter on strike can be out this way.';
      if (!w.type.canInvolveNonStriker && (d.runsOffBat != 0 || d.extraRuns != 0)) {
        return 'No runs can be scored on a ball with this kind of dismissal.';
      }
    }
    return null;
  }
}
