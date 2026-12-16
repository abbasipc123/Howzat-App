import 'dart:convert';
import 'match_details.dart';
import 'models.dart';
import 'scoring.dart';
import 'session.dart';

/// LCM1 text format - identical to MatchCodec.kt so matches are interchangeable
/// between the Kotlin app, Flutter app and Firestore.
class MatchCodec {
  static const _header = 'LCM1';

  /// Java's URLEncoder.encode(text, "UTF-8").
  static String enc(String text) {
    final sb = StringBuffer();
    for (final b in utf8.encode(text)) {
      final c = String.fromCharCode(b);
      if (RegExp(r'[A-Za-z0-9.\-*_]').hasMatch(c)) {
        sb.write(c);
      } else if (b == 0x20) {
        sb.write('+');
      } else {
        sb.write('%${b.toRadixString(16).toUpperCase().padLeft(2, '0')}');
      }
    }
    return sb.toString();
  }

  static String dec(String text) => Uri.decodeQueryComponent(text);

  static String _flag(bool v) => v ? '1' : '0';

  static String encode(MatchSession session) {
    final sb = StringBuffer();
    void line(List<Object> f) => sb.write('${f.join('|')}\n');
    final setup = session.setup;
    final rules = setup.rules;

    line([_header]);
    if (!setup.details.isEmpty) {
      final d = setup.details;
      line(['details', d.startMillis ?? -1, enc(d.venue), d.type.wire, enc(d.tournamentName)]);
    }
    line([
      'rules', rules.oversPerInnings, rules.playersPerTeam, rules.ballsPerOver, rules.widePenaltyRuns, rules.noBallPenaltyRuns,
      _flag(rules.freeHitAfterNoBall), rules.maxOversPerBowler ?? -1, _flag(rules.lastBatterCanBatAlone), rules.maxWicketsOverride ?? -1,
    ]);
    line(['battingFirst', setup.battingFirstTeamId]);
    for (final team in [setup.teamA, setup.teamB]) {
      line(team.code.isEmpty ? ['team', team.id, enc(team.name)] : ['team', team.id, enc(team.name), team.code]);
      for (final p in team.players) {
        line(p.code.isEmpty ? ['player', p.id, enc(p.name)] : ['player', p.id, enc(p.name), p.code]);
      }
    }
    for (final rec in session.innings) {
      final s = rec.setup;
      line(['innings', s.openingStrikerId, s.openingNonStrikerId, s.openingBowlerId]);
      for (final e in rec.events) {
        switch (e) {
          case BallBowled(:final delivery):
            final w = delivery.wicket;
            line([
              'ball', delivery.extra.wire, delivery.runsOffBat, delivery.extraRuns, _flag(delivery.isBoundary),
              w?.type.wire ?? '-', w?.batterOutId ?? -1, w?.fielderId ?? -1,
            ]);
          case NewBatterArrived(:final playerId):
            line(['batter', playerId]);
          case NewBowlerSelected(:final playerId):
            line(['bowler', playerId]);
        }
      }
    }
    return sb.toString();
  }

  static MatchDetails readDetails(String text) {
    final lines = const LineSplitter().convert(text).take(6);
    for (final l in lines) {
      if (l.startsWith('details|')) {
        try {
          return _parseDetails(l.split('|'));
        } catch (_) {
          return const MatchDetails();
        }
      }
    }
    return const MatchDetails();
  }

  static MatchDetails _parseDetails(List<String> f) {
    final start = f.length > 1 ? int.tryParse(f[1]) : null;
    return MatchDetails(
      startMillis: (start != null && start >= 0) ? start : null,
      venue: dec(f.length > 2 ? f[2] : ''),
      type: MatchType.values.firstWhere((t) => t.wire == (f.length > 3 ? f[3] : ''), orElse: () => MatchType.normal),
      tournamentName: dec(f.length > 4 ? f[4] : ''),
    );
  }

  /// Rebuilds a match by replaying events. Never throws.
  static SessionResult decode(String text) {
    try {
      return SessionApplied(_decodeOrThrow(text));
    } catch (e) {
      final m = e is ArgumentError ? '${e.message}' : e.toString();
      return SessionRejected('The saved match could not be read: $m');
    }
  }

  static MatchSession _decodeOrThrow(String text) {
    final lines = const LineSplitter().convert(text).where((l) => l.trim().isNotEmpty).toList();
    if (lines.isEmpty || lines.first != _header) throw ArgumentError('This is not a Howzat match file.');

    MatchRules? rules;
    int? battingFirst;
    var details = const MatchDetails();
    final teams = <_TeamB>[];
    final innings = <_InningsB>[];

    for (final line in lines.skip(1)) {
      final f = line.split('|');
      switch (f[0]) {
        case 'rules':
          rules = MatchRules(
            oversPerInnings: int.parse(f[1]),
            playersPerTeam: int.parse(f[2]),
            ballsPerOver: int.parse(f[3]),
            widePenaltyRuns: int.parse(f[4]),
            noBallPenaltyRuns: int.parse(f[5]),
            freeHitAfterNoBall: f[6] == '1',
            maxOversPerBowler: int.parse(f[7]) >= 0 ? int.parse(f[7]) : null,
            lastBatterCanBatAlone: f[8] == '1',
            maxWicketsOverride: (f.length > 9 && (int.tryParse(f[9]) ?? 0) >= 1) ? int.parse(f[9]) : null,
          );
        case 'details':
          details = _parseDetails(f);
        case 'battingFirst':
          battingFirst = int.parse(f[1]);
        case 'team':
          teams.add(_TeamB(int.parse(f[1]), dec(f[2]), f.length > 3 ? f[3] : ''));
        case 'player':
          if (teams.isEmpty) throw ArgumentError('A player came before any team.');
          teams.last.players.add(Player(int.parse(f[1]), dec(f[2]), f.length > 3 ? f[3] : ''));
        case 'innings':
          innings.add(_InningsB(int.parse(f[1]), int.parse(f[2]), int.parse(f[3])));
        case 'ball':
          if (innings.isEmpty) throw ArgumentError('A ball came before any innings.');
          final outId = int.parse(f[6]);
          final fielder = int.parse(f[7]);
          innings.last.events.add(BallBowled(Delivery(
            extra: ExtraType.fromWire(f[1]),
            runsOffBat: int.parse(f[2]),
            extraRuns: int.parse(f[3]),
            isBoundary: f[4] == '1',
            wicket: f[5] == '-' ? null : Wicket(DismissalType.fromWire(f[5]), outId, fielder >= 0 ? fielder : null),
          )));
        case 'batter':
          if (innings.isEmpty) throw ArgumentError('A batter came before any innings.');
          innings.last.events.add(NewBatterArrived(int.parse(f[1])));
        case 'bowler':
          if (innings.isEmpty) throw ArgumentError('A bowler came before any innings.');
          innings.last.events.add(NewBowlerSelected(int.parse(f[1])));
        default:
          throw ArgumentError('Unknown line: ${f[0]}');
      }
    }

    if (rules == null) throw ArgumentError('The rules are missing.');
    if (battingFirst == null) throw ArgumentError('The batting order is missing.');
    if (teams.length != 2) throw ArgumentError('A match needs exactly two teams.');
    if (innings.isEmpty || innings.length > 2) throw ArgumentError('A match needs one or two innings.');

    final setup = MatchSetup(
      rules: rules,
      teamA: Team(teams[0].id, teams[0].name, teams[0].players, teams[0].code),
      teamB: Team(teams[1].id, teams[1].name, teams[1].players, teams[1].code),
      battingFirstTeamId: battingFirst,
      details: details,
    );

    MatchSession unwrap(SessionResult r) => switch (r) {
          SessionApplied(:final session) => session,
          SessionRejected(:final reason) => throw ArgumentError(reason),
        };

    final first = innings[0];
    var session = unwrap(MatchSession.start(setup, first.striker, first.nonStriker, first.bowler));
    for (final e in first.events) {
      session = unwrap(session.record(e));
    }
    if (innings.length == 2) {
      final second = innings[1];
      session = unwrap(session.startSecondInnings(second.striker, second.nonStriker, second.bowler));
      for (final e in second.events) {
        session = unwrap(session.record(e));
      }
    }
    return session;
  }
}

class _TeamB {
  _TeamB(this.id, this.name, this.code);
  final int id;
  final String name;
  final String code;
  final List<Player> players = [];
}

class _InningsB {
  _InningsB(this.striker, this.nonStriker, this.bowler);
  final int striker, nonStriker, bowler;
  final List<ScoringEvent> events = [];
}
