import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/stores.dart';
import '../domain/discover.dart';
import '../domain/models.dart';
import '../domain/scorecard_text.dart';
import '../domain/codec.dart';
import '../domain/session.dart';
import '../domain/tournament.dart';

/// The public directory: same collections and fields as PublicDirectoryRepository.kt
/// (public_teams, public_matches, public_tournaments, usernames).
class PublicDirectory {
  PublicDirectory({required this.available, required this.logoDir, required this.photoDir, required SharedPreferences prefs}) : _prefs = prefs;

  final bool available;
  final Directory logoDir, photoDir;
  final SharedPreferences _prefs;

  static const teams = 'public_teams', matches = 'public_matches', tournaments = 'public_tournaments', usernames = 'usernames';
  static const pageSize = 30;

  bool get sharingEnabled => _prefs.getBool('sharing_enabled') ?? true;
  set sharingEnabled(bool v) => _prefs.setBool('sharing_enabled', v);

  FirebaseFirestore? get _db => available ? FirebaseFirestore.instance : null;
  FirebaseFirestore _need() => _db ?? (throw StateError('Online features are not set up.'));

  void _fire(Future<void>? f) => f?.catchError((_) {});

  // ------------------------------------------------------------ automatic sharing
  String _logo(String teamId) {
    try {
      final f = File('${logoDir.path}/$teamId.png');
      if (!f.existsSync() || f.lengthSync() <= 0 || f.lengthSync() > 350000) return '';
      return base64Encode(f.readAsBytesSync());
    } catch (_) {
      return '';
    }
  }

  /// Publish the complete team record, including its current player-photo set.
  void shareTeam(String ownerUid, RegisteredTeam team, {void Function()? onCodeClash}) {
    final db = _db;
    if (db == null) return;
    final docId = publicDocId(ownerUid, team.id);
    final data = {
      'ownerUid': ownerUid,
      'name': team.name,
      'nameLower': SearchText.normalize(team.name),
      'searchWords': SearchText.words(team.name).take(20).toList(),
      'players': team.players,
      'publishedAt': DateTime.now().millisecondsSinceEpoch,
      'logoBase64': _logo(team.id),
      'code': team.code,
      'playerCodes': List.generate(team.players.length, (i) => team.playerCode(i)),
      'playerPhotos': _playerPhotos(team),
    };
    void write() => _fire(db.collection(teams).doc(docId).set(data));
    if (team.code.isEmpty || onCodeClash == null) {
      write();
      return;
    }
    db.collection(teams).where('code', isEqualTo: team.code).limit(2).get().then((snap) {
      if (snap.docs.any((d) => d.id != docId)) {
        onCodeClash();
      } else {
        write();
      }
    }).catchError((_) => write());
  }


  String _namePhotoHash(String name) {
    var hash = 0;
    for (final unit in name.trim().toLowerCase().codeUnits) {
      hash = (31 * hash + unit) & 0xffffffff;
    }
    return 'p${hash.toRadixString(16)}';
  }

  Map<String, String> _playerPhotos(RegisteredTeam team) {
    final photos = <String, String>{};
    for (var i = 0; i < team.players.length; i++) {
      final name = team.players[i];
      final code = team.playerCode(i);
      final key = code.isNotEmpty ? 'c${code.toLowerCase()}' : _namePhotoHash(name);
      try {
        final file = File('${photoDir.path}/$key.jpg');
        if (!file.existsSync() || file.lengthSync() <= 0 || file.lengthSync() > 28000) continue;
        photos[code.isNotEmpty ? code : name] = base64Encode(file.readAsBytesSync());
      } catch (_) {}
    }
    return photos;
  }

  void unshareTeam(String ownerUid, String teamId) => _fire(_db?.collection(teams).doc(publicDocId(ownerUid, teamId)).delete());

  void shareMatch(String ownerUid, String matchId, MatchSession session, {String scorerId = ''}) {
    final db = _db;
    if (db == null) return;
    final item = PublicMatch.create(ownerUid: ownerUid, localId: matchId, session: session, now: DateTime.now().millisecondsSinceEpoch, scorerId: scorerId);
    if (item == null) return;
    _fire(db.collection(matches).doc(item.docId).set(item.toMap(), SetOptions(merge: true)));
  }

  void shareMatchAsScorer(String docId, MatchSession session, String scorerId) {
    final enc = MatchCodec.encode(session);
    if (enc.length > PublicMatch.maxEncodedLength) return;
    _fire(_db?.collection(matches).doc(docId).update({
      'encodedSession': enc,
      'summary': ScorecardText.summaryLine(session),
      'live': session.status != MatchStatus.complete,
      'publishedAt': DateTime.now().millisecondsSinceEpoch,
      'scorerId': scorerId,
    }));
  }

  void unshareMatch(String ownerUid, String matchId) => _fire(_db?.collection(matches).doc(publicDocId(ownerUid, matchId)).delete());

  Future<String?> setMatchScorer(String docId, String scorerUid, String scorerName) async {
    try {
      await _need().collection(matches).doc(docId).update({'scorerUid': scorerUid, 'scorerName': scorerName, 'scorerId': ''});
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  void sendBroadcastCommand(String docId, Map<String, dynamic> command) => _fire(_db?.collection(matches).doc(docId).update({'broadcastCommand': command}));

  Stream<List<PublicMatch>> observeMatchesToScore(String uid) {
    final db = _db;
    if (db == null) return const Stream.empty();
    return db.collection(matches).where('scorerUid', isEqualTo: uid).limit(pageSize).snapshots().map(
        (s) => s.docs.map((d) => PublicMatch.fromMap(d.id, d.data())).whereType<PublicMatch>().toList());
  }

  // ------------------------------------------------------------ tournaments
  void shareTournament(String ownerUid, Tournament t) {
    final db = _db;
    if (db == null) return;
    final docId = publicDocId(ownerUid, t.id);
    final data = <String, dynamic>{
      'docId': docId,
      'ownerUid': ownerUid,
      'localId': t.id,
      'name': t.name,
      'nameLower': SearchText.normalize(t.name),
      'searchWords': SearchText.words('${t.name} ${t.teams.map((x) => x.name).join(' ')}'),
      'overs': t.overs,
      'freeHit': t.freeHit,
      'teams': t.teams.map((x) => {'id': x.id, 'name': x.name}).toList(),
      'fixtures': t.fixtures
          .map((f) => {
                'number': f.number,
                'teamAId': f.teamAId,
                'teamBId': f.teamBId,
                'matchId': (f.matchId != null && f.matchId!.isNotEmpty) ? publicDocId(ownerUid, f.matchId!) : '',
                'stage': f.stage,
                'noResult': f.noResult,
                'winnerOverride': f.winnerOverride ?? '',
                'scheduledDate': f.scheduledDate,
                'scheduledTime': f.scheduledTime,
                'venue': f.venue,
              })
          .toList(),
      'adjustments': t.adjustments.map((k, a) => MapEntry(k, a.netRunRate == null ? {'points': a.points} : {'points': a.points, 'netRunRate': a.netRunRate})),
      'venue': t.venue,
      'startDate': t.startDate,
      'endDate': t.endDate,
      'ballsPerOver': t.ballsPerOver,
      'widePenaltyRuns': t.widePenaltyRuns,
      'noBallPenaltyRuns': t.noBallPenaltyRuns,
      'playersPerTeam': t.playersPerTeam,
      'lastBatterCanBatAlone': t.lastBatterCanBatAlone,
      'wicketsPerInnings': t.wicketsPerInnings,
      'juniorMatch': t.juniorMatch,
      'format': t.format,
      'groups': t.groupMaps,
      'publishedAt': DateTime.now().millisecondsSinceEpoch,
    };
    _fire(db.collection(tournaments).doc(docId).set(data, SetOptions(merge: true)));
  }

  void unshareTournament(String ownerUid, String id) => _fire(_db?.collection(tournaments).doc(publicDocId(ownerUid, id)).delete());

  /// Public tournament as a read-only [Tournament] (matchId = public match doc id).
  static Tournament? tournamentFromMap(Map<String, dynamic> d) {
    try {
      final ownerUid = (d['ownerUid'] as String?) ?? '';
      final teamsL = (d['teams'] is List ? d['teams'] as List : const []).whereType<Map>().map((m) => TournamentTeam('${m['id']}', '${m['name'] ?? ''}')).toList();
      final fixtures = (d['fixtures'] is List ? d['fixtures'] as List : const []).whereType<Map>().map((m) {
        final stored = (m['matchId'] as String?)?.trim();
        String? mid = (stored == null || stored.isEmpty) ? null : stored;
        if (mid != null && ownerUid.isNotEmpty && !mid.startsWith('${ownerUid}_')) mid = publicDocId(ownerUid, mid);
        final wo = m['winnerOverride'] as String?;
        return Fixture(
          number: (m['number'] as num).toInt(),
          teamAId: m['teamAId'] as String,
          teamBId: m['teamBId'] as String,
          matchId: mid,
          stage: (m['stage'] as String?) ?? Stage.league,
          noResult: m['noResult'] == true,
          winnerOverride: (wo == null || wo.isEmpty) ? null : wo,
          scheduledDate: (m['scheduledDate'] as String?) ?? '',
          scheduledTime: (m['scheduledTime'] as String?) ?? '',
          venue: (m['venue'] as String?) ?? '',
        );
      }).toList();
      final adj = <String, TableAdjustment>{};
      if (d['adjustments'] is Map) {
        (d['adjustments'] as Map).forEach((k, v) {
          if (v is Map) adj['$k'] = TableAdjustment((v['points'] as num?)?.toInt() ?? 0, (v['netRunRate'] as num?)?.toDouble());
        });
      }
      if (teamsL.length < 2) return null;
      int i(String k, int def) => (d[k] as num?)?.toInt() ?? def;
      return Tournament(
        id: d['localId'] as String, name: d['name'] as String, overs: (d['overs'] as num).toInt(), freeHit: d['freeHit'] == true, teams: teamsL,
        fixtures: fixtures, adjustments: adj, venue: (d['venue'] as String?) ?? '', startDate: (d['startDate'] as String?) ?? '',
        endDate: (d['endDate'] as String?) ?? '', ballsPerOver: i('ballsPerOver', 6), widePenaltyRuns: i('widePenaltyRuns', 1),
        noBallPenaltyRuns: i('noBallPenaltyRuns', 1), playersPerTeam: i('playersPerTeam', 11), lastBatterCanBatAlone: d['lastBatterCanBatAlone'] == true,
        wicketsPerInnings: i('wicketsPerInnings', 0), juniorMatch: d['juniorMatch'] == true, format: (d['format'] as String?) ?? 'Round robin', groups: Tournament.groupsFrom(d['groups']),
      );
    } catch (_) {
      return null;
    }
  }

  /// (owner uid, tournament) pairs.
  Stream<List<(String, Tournament)>> observePublicTournaments() {
    final db = _db;
    if (db == null) return const Stream.empty();
    return db.collection(tournaments).orderBy('publishedAt', descending: true).limit(200).snapshots().map((s) => [
          for (final d in s.docs)
            if (tournamentFromMap(d.data()) case final t?) ((d.data()['ownerUid'] as String?) ?? '', t),
        ]);
  }

  // ------------------------------------------------------------ usernames
  Future<String> claimUsername(String uid, String username) async {
    final name = Usernames.normalize(username);
    final p = Usernames.problem(name);
    if (p != null) throw ArgumentError(p);
    final db = _need();
    final ref = db.collection(usernames).doc(name);
    await db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (snap.exists && snap.data()?['uid'] != uid) throw StateError('That username is already taken.');
      tx.set(ref, {'uid': uid, 'username': name, 'createdAt': DateTime.now().millisecondsSinceEpoch});
    });
    return name;
  }

  Future<(String, String)?> findUsername(String username) async {
    final name = Usernames.normalize(username);
    final doc = await _need().collection(usernames).doc(name).get();
    final uid = doc.data()?['uid'];
    return (!doc.exists || uid is! String) ? null : (uid, name);
  }

  Future<String?> usernameOf(String uid) async {
    try {
      final s = await _need().collection(usernames).where('uid', isEqualTo: uid).limit(1).get();
      return s.docs.isEmpty ? null : s.docs.first.data()['username'] as String?;
    } catch (_) {
      return null;
    }
  }

  Future<void> removeAllMine(String ownerUid) async {
    final db = _need();
    for (final c in [teams, matches]) {
      final docs = await db.collection(c).where('ownerUid', isEqualTo: ownerUid).get();
      for (final d in docs.docs) {
        await d.reference.delete();
      }
    }
  }

  // ------------------------------------------------------------ search / observe
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _searchDocs(CollectionReference<Map<String, dynamic>> c, String q, String lowerField) async {
    if (q.isEmpty) return (await c.orderBy('publishedAt', descending: true).limit(pageSize).get()).docs;
    final first = SearchText.words(q).first;
    final results = await Future.wait([
      c.where(lowerField, isGreaterThanOrEqualTo: q).where(lowerField, isLessThanOrEqualTo: SearchText.prefixEnd(q)).limit(pageSize).get(),
      c.where('searchWords', arrayContains: first).limit(pageSize).get(),
    ]);
    final byPrefix = results[0].docs, byWord = results[1].docs;
    final seen = <String>{};
    return [...byPrefix, ...byWord].where((d) => seen.add(d.id)).toList();
  }

  Future<List<PublicTeam>> searchTeams(String query) async {
    final q = SearchText.normalize(query);
    final db = _need();
    final docs = await _searchDocs(db.collection(teams), q, 'nameLower');
    final byName = docs.map((d) => PublicTeam.fromMap(d.id, d.data())).whereType<PublicTeam>().where((t) => q.isEmpty || SearchText.matchesAllWords(t.name, q)).toList();
    var byCode = <PublicTeam>[];
    if (ShortId.looksLikeId(query)) {
      final s = await db.collection(teams).where('code', isEqualTo: ShortId.normalize(query)).limit(pageSize).get();
      byCode = s.docs.map((d) => PublicTeam.fromMap(d.id, d.data())).whereType<PublicTeam>().toList();
    }
    final seen = <String>{};
    final all = [...byCode, ...byName].where((t) => seen.add(t.docId)).toList();
    all.sort((a, b) {
      final ac = byCode.any((x) => x.docId == a.docId) ? 1 : 0, bc = byCode.any((x) => x.docId == b.docId) ? 1 : 0;
      return bc != ac ? bc - ac : b.publishedAt.compareTo(a.publishedAt);
    });
    return all;
  }

  Future<List<PublicMatch>> searchMatches(String query) async {
    final q = SearchText.normalize(query);
    final docs = await _searchDocs(_need().collection(matches), q, 'titleLower');
    final out = docs
        .map((d) => PublicMatch.fromMap(d.id, d.data()))
        .whereType<PublicMatch>()
        .where((m) => q.isEmpty || SearchText.matchesAllWords('${m.teamA} ${m.teamB}', q))
        .toList()
      ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
    return out;
  }

  /// One public team by document id (owner id + team id), or null if it was never shared.
  Future<PublicTeam?> getTeam(String docId) async {
    try {
      final d = await _need().collection(teams).doc(docId).get();
      return d.data() == null ? null : PublicTeam.fromMap(d.id, d.data()!);
    } catch (_) {
      return null;
    }
  }

  /// The public team with this short id (code), or null when no shared team has it. If several shared
  /// copies carry the same id, one that has a logo is preferred. Throws when the lookup itself fails.
  Future<PublicTeam?> getTeamByCode(String code) async {
    final c = ShortId.normalize(code);
    if (c.isEmpty) return null;
    final s = await _need().collection(teams).where('code', isEqualTo: c).limit(10).get();
    final list = s.docs.map((d) => PublicTeam.fromMap(d.id, d.data())).whereType<PublicTeam>().toList();
    if (list.isEmpty) return null;
    return list.where((t) => t.logoBase64 != null).firstOrNull ?? list.first;
  }

  /// Public players matching a name or a player id: (team, player name, player id).
  Future<List<(PublicTeam, String, String)>> searchPlayers(String query) async {
    final q = SearchText.normalize(query);
    if (q.isEmpty) return const [];
    final db = _need();
    final sources = <PublicTeam>[];
    if (ShortId.looksLikeId(query)) {
      try {
        final s = await db.collection(teams).where('playerCodes', arrayContains: ShortId.normalize(query)).limit(pageSize).get();
        sources.addAll(s.docs.map((d) => PublicTeam.fromMap(d.id, d.data())).whereType<PublicTeam>());
      } catch (_) {}
    }
    final byName = await searchTeams(query);
    final recent = await searchTeams('');
    sources.addAll([...byName, ...recent]);
    final out = <(PublicTeam, String, String)>[];
    final seen = <String>{};
    final upper = ShortId.looksLikeId(query) ? ShortId.normalize(query) : '';
    for (final team in sources) {
      for (var i = 0; i < team.players.length; i++) {
        final name = team.players[i];
        final code = i < team.playerCodes.length ? team.playerCodes[i] : '';
        final byCode = code.isNotEmpty && upper.isNotEmpty && code.toUpperCase() == upper;
        if ((SearchText.matchesAllWords(name, q) || byCode) && seen.add('${team.docId}|${name.toLowerCase()}')) out.add((team, name, code));
      }
    }
    return out;
  }

  /// A team's public matches: by short id (survives renames) plus by name (older matches).
  Future<List<PublicMatch>> matchesOfTeam(String teamName, String teamCode) async {
    final byName = await searchMatches(teamName);
    var byCode = <PublicMatch>[];
    if (teamCode.isNotEmpty) {
      final s = await _need().collection(matches).where('searchWords', arrayContains: teamCode.toLowerCase()).limit(pageSize).get();
      byCode = s.docs.map((d) => PublicMatch.fromMap(d.id, d.data())).whereType<PublicMatch>().toList();
    }
    final seen = <String>{};
    return [...byCode, ...byName].where((m) => seen.add(m.docId)).toList()..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
  }

  Future<List<PublicMatch>> recentMatches({int limit = 200}) async {
    final s = await _need().collection(matches).orderBy('publishedAt', descending: true).limit(limit).get();
    return s.docs.map((d) => PublicMatch.fromMap(d.id, d.data())).whereType<PublicMatch>().toList();
  }

  Stream<List<PublicMatch>> observeLive() {
    final db = _db;
    if (db == null) return const Stream.empty();
    // Read by recency, not by the `live` flag: matches that were abandoned keep
    // live=true for ever and would fill a limited query, hiding the real ones.
    // A single-field filter and order, so no new Firestore index is needed.
    final since = DateTime.now().millisecondsSinceEpoch - const Duration(hours: 6).inMilliseconds;
    return db.collection(matches).where('publishedAt', isGreaterThan: since).orderBy('publishedAt', descending: true).limit(200).snapshots().map(
        (s) => s.docs.map((d) => PublicMatch.fromMap(d.id, d.data())).whereType<PublicMatch>().where((m) => m.live).toList());
  }

  Stream<PublicMatch?> observeMatch(String docId) {
    final db = _db;
    if (db == null) return const Stream.empty();
    return db.collection(matches).doc(docId).snapshots().map((s) => s.data() == null ? null : PublicMatch.fromMap(s.id, s.data()!));
  }
}
