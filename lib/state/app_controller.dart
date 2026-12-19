import '../core/friendly_error.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show imageCache;
import 'package:path_provider/path_provider.dart';
import '../data/stores.dart';
import '../domain/codec.dart';
import '../domain/match_details.dart';
import '../domain/models.dart';
import '../domain/scoring.dart';
import '../domain/session.dart';
import '../domain/tournament.dart';
import '../domain/tournament_logic.dart';
import '../domain/discover.dart';
import '../domain/stats.dart';
import '../sync/public_directory.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../sync/auth_repository.dart';
import '../sync/sync_repository.dart';

String _uuid() {
  final r = Random.secure();
  String h(int n) => List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();
  return '${h(8)}-${h(4)}-4${h(3)}-${(8 + r.nextInt(4)).toRadixString(16)}${h(3)}-${h(12)}';
}

/// One place for app state. Mirrors what MatchViewModel does, split into small clear methods.
class AppController extends ChangeNotifier {
  AppController._(this.auth, this.matchStore, this.teamStore, this.tournamentStore, this.clubStore, this.manualStore, this.images, this.sync, this.publicDir, this.prefs, this.rootPath);

  final AuthRepository auth;
  final FileMatchStore matchStore;
  final TeamStore teamStore;
  final TournamentStore tournamentStore;
  final ClubStore clubStore;
  final ManualEntryStore manualStore;
  final ImageFiles images;
  final SyncRepository sync;
  final PublicDirectory publicDir;
  final SharedPreferences prefs;
  final String rootPath;

  static Future<AppController> create({required AuthRepository auth, required bool firebaseReady, required SharedPreferences prefs}) async {
    final root = await getApplicationSupportDirectory(); // == Android filesDir, where the Kotlin app kept its data
    String p(String s) => '${root.path}/$s';
    final matches = FileMatchStore(Directory(p('matches')));
    final teams = TeamStore(Directory(p('teams')));
    final tournaments = TournamentStore(Directory(p('tournaments')));
    final clubs = ClubStore(File(p('extras/clubs.lcc')));
    final manual = ManualEntryStore(File(p('extras/manual.lce')));
    final images = ImageFiles(Directory(p('logos')), Directory(p('photos')));
    final pending = PendingSyncStore(File(p('extras/pending_sync.json')));
    late AppController c;
    final sync = SyncRepository(
      auth: auth, matches: matches, teams: teams, tournaments: tournaments, clubs: clubs, manual: manual,
      images: images, pending: pending, firestoreAvailable: firebaseReady, onDataChanged: () => c.refresh(),
    );
    final pub = PublicDirectory(available: firebaseReady, logoDir: Directory(p('logos')), photoDir: Directory(p('photos')), prefs: prefs);
    c = AppController._(auth, matches, teams, tournaments, clubs, manual, images, sync, pub, prefs, root.path);
    sync.addListener(c.notifyListeners);
    auth.addListener(c._onAuth);
    c.refresh();
    c._onAuth();
    return c;
  }

  // ---------------------------------------------------------------- lists
  List<SavedMatch> savedMatches = [];
  List<RegisteredTeam> teams = [];
  List<Tournament> tournaments = [];
  List<Club> clubs = [];
  List<ManualEntry> manualEntries = [];

  void refresh() {
    savedMatches = matchStore.list();
    teams = _withMissingCodes(teamStore.list());
    tournaments = tournamentStore.list();
    clubs = clubStore.list();
    manualEntries = manualStore.list();
    notifyListeners();
  }

  /// Teams made before short ids existed get theirs the first time the app opens (same rule as the Kotlin app).
  List<RegisteredTeam> _withMissingCodes(List<RegisteredTeam> list) {
    if (list.every((t) => !t.needsCodes)) return list;
    final taken = {for (final t in list) ...[t.code, ...t.playerCodes]}..remove('');
    String fresh() {
      final c = ShortId.generate(taken);
      taken.add(c);
      return c;
    }

    return list.map((t) {
      if (!t.needsCodes) return t;
      final u = RegisteredTeam(
        t.id, t.name, t.players,
        code: t.code.isEmpty ? fresh() : t.code,
        playerCodes: [for (var i = 0; i < t.players.length; i++) t.playerCode(i).isEmpty ? fresh() : t.playerCode(i)],
      );
      try {
        teamStore.save(u);
        if (!u.isImported) {
          sync.markItemPending(u.id, EntityType.team);
          _shareTeam(u);
        }
      } catch (_) {
        return t;
      }
      return u;
    }).toList();
  }

  List<SavedMatch> get liveMatches => savedMatches.where((m) => m.session.status != MatchStatus.complete).toList();
  List<SavedMatch> get finishedMatches => savedMatches.where((m) => m.session.status == MatchStatus.complete).toList();

  // ---------------------------------------------------------------- teams
  String newTeamId() => 't${DateTime.now().millisecondsSinceEpoch}';

  /// Returns an error message, or null on success. Players keep their id when the name stays in the list.
  String? saveTeam({String? id, required String name, required List<String> players}) {
    final cleanName = name.trim();
    final list = players.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (cleanName.isEmpty) return 'Team name cannot be blank.';
    if (list.length < 2) return 'A team needs at least 2 players.';
    final teamId = id ?? newTeamId();
    final old = teams.where((t) => t.id == teamId).firstOrNull;
    final taken = {for (final t in teams) ...[t.code, ...t.playerCodes]}..remove('');
    String fresh() {
      final c = ShortId.generate(taken);
      taken.add(c);
      return c;
    }

    final code = (old != null && old.code.isNotEmpty) ? old.code : fresh();
    final keep = <String, String>{};
    if (old != null) {
      for (var i = 0; i < old.players.length; i++) {
        if (old.playerCode(i).isNotEmpty) keep.putIfAbsent(old.players[i].toLowerCase(), () => old.playerCode(i));
      }
    }
    final codes = [for (final n in list) keep.remove(n.toLowerCase()) ?? fresh()];
    try {
      teamStore.save(RegisteredTeam(teamId, cleanName, list, code: code, playerCodes: codes));
    } catch (e) {
      return 'Could not save the team: $e';
    }
    sync.markItemPending(teamId, EntityType.team);
    _shareTeam(RegisteredTeam(teamId, cleanName, list, code: code, playerCodes: codes));
    refresh();
    return null;
  }

  void deleteTeam(String id) {
    final u = _uid;
    if (u != null) publicDir.unshareTeam(u, id);
    teamStore.delete(id);
    images.delete('team_$id');
    sync.markItemPending('team_$id', EntityType.image, isDelete: true);
    sync.markItemPending(id, EntityType.team, isDelete: true);
    refresh();
  }

  /// Saves a picked logo (PNG bytes) for a team.
  void setTeamLogo(String teamId, List<int> pngBytes) {
    final f = images.fileForKey('team_$teamId');
    if (f == null) return;
    f.writeAsBytesSync(pngBytes);
    sync.markItemPending('team_$teamId', EntityType.image);
    notifyListeners();
  }

  void removeTeamLogo(String teamId) {
    images.delete('team_$teamId');
    sync.markItemPending('team_$teamId', EntityType.image, isDelete: true);
    notifyListeners();
  }

  String _playerPhotoKey(String name, String code) {
    if (code.isNotEmpty) return 'player_c${code.toLowerCase()}';
    var hash = 0;
    for (final unit in name.trim().toLowerCase().codeUnits) {
      hash = (31 * hash + unit) & 0xffffffff;
    }
    return 'player_p${hash.toRadixString(16)}';
  }

  void savePlayerPhoto(String name, String code, List<int> bytes) {
    final key = _playerPhotoKey(name, code);
    final file = images.fileForKey(key);
    if (file == null) return;
    file.writeAsBytesSync(bytes, flush: true);
    sync.markItemPending(key, EntityType.image);
    _reshareTeamsWithPlayer(name, code);
    notifyListeners();
  }

  void removePlayerPhoto(String name, String code) {
    final key = _playerPhotoKey(name, code);
    images.delete(key);
    sync.markItemPending(key, EntityType.image, isDelete: true);
    _reshareTeamsWithPlayer(name, code);
    notifyListeners();
  }

  void _reshareTeamsWithPlayer(String name, String code) {
    for (final team in teams) {
      final hasPlayer = code.isNotEmpty
          ? team.playerCodes.contains(code)
          : team.players.any((p) => p.toLowerCase() == name.toLowerCase());
      if (hasPlayer) _shareTeam(team);
    }
  }

  // ---------------------------------------------------------------- match flow
  MatchSetup? pendingSetup;
  final Map<int, String> savedTeamIds = {};
  String? activeMatchId;
  MatchSession? session;
  String? message;
  String? saveWarning;

  Team _buildTeam(int id, int firstPlayerId, RegisteredTeam? saved, String fallbackName, int size) {
    final name = saved?.name ?? fallbackName;
    final players = saved != null
        ? [for (var i = 0; i < saved.players.length; i++) Player(firstPlayerId + i, saved.players[i], saved.playerCode(i))]
        : [for (var i = 0; i < size; i++) Player(firstPlayerId + i, '$name ${i + 1}')];
    return Team(id, name, players, saved?.code ?? '');
  }

  /// Step 1 -> builds the setup. Returns an error message or null.
  String? prepareMatch({
    required RegisteredTeam? savedA,
    required RegisteredTeam? savedB,
    required String nameA,
    required String nameB,
    required int overs,
    required int ballsPerOver,
    required int widePenalty,
    required int noBallPenalty,
    required int playersPerTeam,
    required bool freeHit,
    required bool lastBatterCanBatAlone,
    required int? maxWickets,
    required bool teamBFirst,
    required MatchDetails details,
  }) {
    _startingTournament = null;
    _startingFixture = null;
    final a = savedA?.name ?? nameA.trim();
    final b = savedB?.name ?? nameB.trim();
    if (a.isEmpty || b.isEmpty) return 'Choose or name both teams.';
    // Teams are told apart by id / team code, not by name, so different teams with the same name can
    // play each other. Public teams are imported with their code, so this covers them too.
    // Only two typed-in (quick) teams have nothing but a name to compare.
    final sameTeam = (savedA != null && savedB != null)
        ? (savedA.id == savedB.id || (savedA.code.isNotEmpty && savedA.code == savedB.code))
        : (savedA == null && savedB == null) && a.toLowerCase() == b.toLowerCase();
    if (sameTeam) return 'The two teams must be different.';
    if (overs < 1 || overs > 50) return 'Overs per innings must be between 1 and 50.';
    if (ballsPerOver < 1 || ballsPerOver > 12) return 'Balls per over must be between 1 and 12.';
    if (widePenalty < 0 || widePenalty > 10 || noBallPenalty < 0 || noBallPenalty > 10) return 'Wide and no-ball penalties must be between 0 and 10.';
    if (maxWickets != null && (maxWickets < 1 || maxWickets > 22)) return 'Wickets must be between 1 and 22.';
    try {
      final sizeA = savedA?.players.length ?? 0;
      final sizeB = savedB?.players.length ?? 0;
      final rules = MatchRules(
        oversPerInnings: overs,
        playersPerTeam: [playersPerTeam, sizeA, sizeB, 2].reduce(max),
        ballsPerOver: ballsPerOver,
        widePenaltyRuns: widePenalty,
        noBallPenaltyRuns: noBallPenalty,
        freeHitAfterNoBall: freeHit,
        maxOversPerBowler: max(1, overs ~/ 5),
        lastBatterCanBatAlone: lastBatterCanBatAlone,
        maxWicketsOverride: maxWickets,
      );
      final t1 = _buildTeam(1, 1, savedA, a, sizeA);
      final t2 = _buildTeam(2, 1 + sizeA, savedB, b, sizeB);
      final cleaned = details.cleaned();
      final d = MatchDetails(
          startMillis: cleaned.startMillis ?? DateTime.now().millisecondsSinceEpoch, venue: cleaned.venue, type: cleaned.type, tournamentName: cleaned.tournamentName);
      pendingSetup = MatchSetup(rules: rules, teamA: t1, teamB: t2, battingFirstTeamId: teamBFirst ? 2 : 1, details: d);
      savedTeamIds
        ..clear()
        ..[1] = savedA?.id ?? ''
        ..[2] = savedB?.id ?? '';
      session = null;
      activeMatchId = null;
      notifyListeners();
      return null;
    } on ArgumentError catch (e) {
      return '${e.message}';
    }
  }

  /// Adds a player on the lineup screen (belongs to this match; also added to the saved team if there is one).
  String? addLineupPlayer(int teamId, String name, {required bool secondInnings}) {
    try {
      if (secondInnings) {
        final cur = session;
        if (cur == null) return 'No match.';
        if (teamId != cur.setup.secondBattingTeam.id) return "Players can't be added to a team that has already batted.";
        final r = cur.addPlayerToSecondBattingTeam(name);
        if (r is SessionRejected) return r.reason;
        session = (r as SessionApplied).session;
        _addToSavedTeam(teamId, session!.setup);
      } else {
        final p = pendingSetup;
        if (p == null) return 'No match setup.';
        pendingSetup = p.withAddedPlayer(teamId, name);
        _addToSavedTeam(teamId, pendingSetup!);
      }
      notifyListeners();
      return null;
    } on ArgumentError catch (e) {
      return '${e.message}';
    }
  }

  void _addToSavedTeam(int matchTeamId, MatchSetup setup) {
    final team = setup.teamA.id == matchTeamId ? setup.teamA : setup.teamB;
    final savedId = savedTeamIds[matchTeamId];
    final saved = (savedId != null && savedId.isNotEmpty) ? teams.where((t) => t.id == savedId).firstOrNull : null;
    if (saved == null) return;
    final added = team.players.last;
    if (saved.players.any((n) => n.toLowerCase() == added.name.toLowerCase())) return;
    final code = added.code.isNotEmpty ? added.code : ShortId.generate({for (final t in teams) ...[t.code, ...t.playerCodes]});
    final u = RegisteredTeam(saved.id, saved.name, [...saved.players, added.name],
        code: saved.code, playerCodes: [for (var i = 0; i < saved.players.length; i++) saved.playerCode(i), code]);
    teamStore.save(u);
    if (!u.isImported) sync.markItemPending(u.id, EntityType.team);
    _shareTeam(u);
    teams = teamStore.list();
  }

  /// Starts the match (first innings) or the second innings. Returns error or null.
  String? confirmLineup(int striker, int nonStriker, int bowler, {required bool secondInnings}) {
    if (secondInnings) {
      final cur = session;
      if (cur == null) return 'No match.';
      final r = cur.startSecondInnings(striker, nonStriker, bowler);
      if (r is SessionRejected) return r.reason;
      session = (r as SessionApplied).session;
      _persist();
      notifyListeners();
      return null;
    }
    final setup = pendingSetup;
    if (setup == null) return 'No match setup.';
    final r = MatchSession.start(setup, striker, nonStriker, bowler);
    if (r is SessionRejected) return r.reason;
    session = (r as SessionApplied).session;
    activeMatchId = _uuid();
    pendingSetup = null;
    _persist();
    _linkPendingFixture(activeMatchId!);
    _restartWatch();
    notifyListeners();
    return null;
  }

  void openMatch(SavedMatch m) {
    session = m.session;
    activeMatchId = m.id;
    message = null;
    _restartWatch();
    notifyListeners();
  }

  /// Local id of a public match that belongs to this account, or null for anyone else's match.
  String? ownLocalId(PublicMatch m) {
    final uid = _uid;
    if (uid == null || m.ownerUid != uid) return null;
    final prefix = '${uid}_';
    return m.docId.startsWith(prefix) ? m.docId.substring(prefix.length) : null;
  }

  /// The saved copy of one of this account's public matches. When this phone has no copy yet
  /// (for example right after logging back in), the shared copy is saved here so it can be scored again.
  SavedMatch? restoreOwnMatch(PublicMatch m) {
    final id = ownLocalId(m);
    if (id == null) return null;
    final local = savedMatches.where((x) => x.id == id).firstOrNull;
    if (local != null) return local;
    final s = m.session;
    if (s == null) return null;
    try {
      matchStore.save(id, s);
      sync.markItemPending(id, EntityType.match);
    } catch (_) {
      return null;
    }
    savedMatches = matchStore.list();
    notifyListeners();
    return savedMatches.where((x) => x.id == id).firstOrNull;
  }

  void closeMatch({String? notice}) {
    if (scoringAsSecondPhone) _handBackScoring();
    session = null;
    activeMatchId = null;
    message = null;
    _notice = notice;
    _restartWatch();
    refresh();
  }

  String? _notice;
  String? takeNotice() {
    final n = _notice;
    _notice = null;
    return n;
  }

  void deleteMatch(String id) {
    final u = _uid;
    if (u != null) publicDir.unshareMatch(u, id);
    matchStore.delete(id);
    sync.markItemPending(id, EntityType.match, isDelete: true);
    if (activeMatchId == id) closeMatch();
    refresh();
  }

  // ---------------------------------------------------------------- scoring actions
  bool _apply(SessionResult r) {
    switch (r) {
      case SessionRejected(:final reason):
        message = reason;
        notifyListeners();
        return false;
      case SessionApplied(session: final s):
        message = null;
        session = s;
        _persist();
        notifyListeners();
        return true;
    }
  }

  bool score(Delivery d) => session != null && _apply(session!.record(BallBowled(d)));
  bool selectBatter(int id) => session != null && _apply(session!.record(NewBatterArrived(id)));
  bool selectBowler(int id) => session != null && _apply(session!.record(NewBowlerSelected(id)));
  bool undo() => session != null && _apply(session!.undo());
  bool replaceEvent(int i, ScoringEvent e) => session != null && _apply(session!.replaceEvent(i, e));
  bool removeEvent(int i) => session != null && _apply(session!.removeEvent(i));

  String? addPlayerDuringMatch(int teamId, String name) {
    final s = session;
    if (s == null) return 'No match.';
    final r = s.addPlayerDuringMatch(teamId, name);
    if (r is SessionRejected) return r.reason;
    session = (r as SessionApplied).session;
    _addToSavedTeam(teamId, session!.setup);
    _persist();
    notifyListeners();
    return null;
  }

  void _persist() {
    final id = activeMatchId, s = session;
    if (id == null || s == null) return;
    if (scoringAsSecondPhone && id == secondPhoneMatchId) {
      // The match belongs to the camera phone's account: send the score there, keep nothing here.
      _secondPhoneSession = s;
      _shareMatch(id, s);
      return;
    }
    try {
      matchStore.save(id, s);
      sync.markItemPending(id, EntityType.match);
      _shareMatch(id, s);
      saveWarning = null;
      savedMatches = matchStore.list();
    } catch (e) {
      saveWarning = 'Could not auto-save: $e';
    }
  }


  // ---------------------------------------------------------------- public sharing
  String? get _uid => auth.currentUser?.uid;
  bool get sharingEnabled => publicDir.sharingEnabled;

  void _shareTeam(RegisteredTeam team) {
    final u = _uid;
    if (u == null || team.isImported || !publicDir.sharingEnabled) return;
    publicDir.shareTeam(u, team, onCodeClash: () => _renewTeamCode(team.id));
  }

  /// Another public team already uses this short id (very unlikely): give this team a new one and share again.
  void _renewTeamCode(String teamId) {
    final cur = teamStore.load(teamId);
    if (cur == null) return;
    final taken = {for (final t in teams) ...[t.code, ...t.playerCodes]}..remove('');
    final u = RegisteredTeam(cur.id, cur.name, cur.players, code: ShortId.generate(taken), playerCodes: cur.playerCodes);
    try {
      teamStore.save(u);
      sync.markItemPending(u.id, EntityType.team);
      refresh();
      final uid = _uid;
      if (uid != null && publicDir.sharingEnabled) publicDir.shareTeam(uid, u);
    } catch (_) {}
  }

  void _shareMatch(String id, MatchSession s) {
    final u = _uid;
    if (u == null || !publicDir.sharingEnabled) return;
    _lastShareAt = DateTime.now().millisecondsSinceEpoch;
    if (scoringAsSecondPhone && id == secondPhoneMatchId) {
      // Scoring somebody else's match: only the score is saved, to their public copy.
      publicDir.shareMatchAsScorer(id, s, deviceId);
    } else {
      publicDir.shareMatch(u, id, s);
    }
  }

  /// After sign-in: puts everything on this phone into the public directory (tournaments are always public).
  void shareEverything() {
    final u = _uid;
    if (u == null) return;
    for (final t in tournamentStore.list()) {
      publicDir.shareTournament(u, t);
    }
    if (!publicDir.sharingEnabled) return;
    for (final t in teams.where((t) => !t.isImported)) {
      _shareTeam(t);
    }
    for (final m in savedMatches) {
      publicDir.shareMatch(u, m.id, m.session);
    }
  }

  Future<void> setSharing(bool on) async {
    publicDir.sharingEnabled = on;
    final u = _uid;
    if (u != null) {
      if (on) {
        shareEverything();
      } else {
        try {
          await publicDir.removeAllMine(u);
        } catch (_) {}
      }
    }
    notifyListeners();
  }

  String? myUsername;
  String? usernameMessage;

  Future<void> refreshUsername() async {
    final u = _uid;
    myUsername = u == null ? null : await publicDir.usernameOf(u);
    notifyListeners();
  }

  Future<void> saveUsername(String requested) async {
    final user = auth.currentUser;
    if (user == null) return;
    final wanted = requested.trim().isEmpty ? Usernames.suggest(user.email) : requested;
    final problem = Usernames.problem(wanted);
    if (problem != null) {
      usernameMessage = problem;
      notifyListeners();
      return;
    }
    try {
      myUsername = await publicDir.claimUsername(user.uid, wanted);
      usernameMessage = 'Username saved.';
    } catch (e) {
      usernameMessage = friendlyError(e);
    }
    notifyListeners();
  }


  // ---------------------------------------------------------------- second scorer (two phones, one match)
  static const _heartbeatMs = 30000, _freshMs = 90000;
  final String deviceId = _uuid();
  bool scoringAsSecondPhone = false;
  bool otherPhoneScoring = false;
  String? secondScorerName, secondScorerMessage, secondPhoneMatchId;
  List<PublicMatch> scorerInvites = [];
  MatchSession? _secondPhoneSession;
  bool _claimSeen = false;
  int _lastShareAt = 0, _lastRemoteAt = 0;
  String? _lastAppliedEncoded, _watchKey, _invitesFor;
  StreamSubscription<PublicMatch?>? _matchSub;
  StreamSubscription<List<PublicMatch>>? _invitesSub;
  Timer? _timer;

  void _onAuth() {
    _restartWatch();
    final uid = _uid;
    if (uid == null) {
      _autoSyncedFor = null;
    } else if (!_signingIn && _autoSyncedFor != uid && sync.firestoreAvailable) {
      // A login that was restored when the app opened: pull the account's data down as well.
      _autoSyncedFor = uid;
      sync.performSync().then((_) => refresh()).catchError((_) {});
    }
    if (_invitesFor != uid) {
      _invitesFor = uid;
      _invitesSub?.cancel();
      scorerInvites = [];
      if (uid != null && publicDir.available) {
        _invitesSub = publicDir.observeMatchesToScore(uid).listen((l) {
          scorerInvites = l.where((m) => m.live && m.scorerUid == uid).toList();
          notifyListeners();
        }, onError: (_) {});
      }
    }
    notifyListeners();
  }

  /// Watches the shared copy of the open match: second scorer changes, takeovers, heartbeat.
  void _restartWatch() {
    final id = activeMatchId, uid = _uid;
    final key = '$id|$uid|${publicDir.sharingEnabled}|$scoringAsSecondPhone';
    if (key == _watchKey) return;
    _watchKey = key;
    _matchSub?.cancel();
    _timer?.cancel();
    otherPhoneScoring = false;
    secondScorerName = null;
    pendingBroadcastCommand = null;
    _lastBroadcastCommandId = null;
    if (id == null || uid == null || !publicDir.sharingEnabled || !publicDir.available) return;
    final asScorer = scoringAsSecondPhone && id == secondPhoneMatchId;
    final docId = asScorer ? id : publicDocId(uid, id);

    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (otherPhoneScoring && now - _lastRemoteAt > _freshMs) {
        otherPhoneScoring = false;
        notifyListeners();
      }
      if (scoringAsSecondPhone) {
        final s = session;
        if (s != null) {
          _secondPhoneSession = s;
          if (now - _lastShareAt > _heartbeatMs) _shareMatch(id, s);
        }
      }
    });

    _matchSub = publicDir.observeMatch(docId).listen((doc) {
      if (doc == null) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (asScorer) {
        if (doc.scorerUid != uid) {
          closeMatch(notice: 'You are no longer the scorer for this match.');
        } else if (doc.scorerId == deviceId) {
          _claimSeen = true;
        } else if (_claimSeen) {
          // Once our own claim has come back, any other writer means the camera phone took over.
          closeMatch(notice: 'The camera phone took over scoring.');
        }
      } else {
        secondScorerName = doc.scorerName.isEmpty ? null : doc.scorerName;
        final commandId = doc.broadcastCommand['id'];
        if (commandId is String && commandId.isNotEmpty && commandId != _lastBroadcastCommandId) {
          _lastBroadcastCommandId = commandId;
          pendingBroadcastCommand = doc.broadcastCommand;
        }
        final other = doc.scorerId.isNotEmpty && doc.scorerId != deviceId && now - doc.publishedAt < _freshMs;
        if (other) {
          _lastRemoteAt = doc.publishedAt;
          otherPhoneScoring = true;
          _applyRemote(doc, id);
        } else {
          otherPhoneScoring = false;
        }
      }
      notifyListeners();
    }, onError: (_) {});
  }

  /// Camera phone: a graphics command waiting to be applied to the broadcast.
  Map<String, dynamic>? pendingBroadcastCommand;
  String? _lastBroadcastCommandId;

  void consumeRemoteBroadcastCommand(String id) {
    if (pendingBroadcastCommand?['id'] == id) pendingBroadcastCommand = null;
  }

  /// Second scorer: send a graphics-only command to the camera phone.
  void sendRemoteBroadcastCommand(String type, [Map<String, Object?> payload = const {}]) {
    final docId = secondPhoneMatchId;
    if (!scoringAsSecondPhone || docId == null) return;
    publicDir.sendBroadcastCommand(docId, {
      'id': _uuid(),
      'type': type,
      'payload': payload,
      'sentAt': DateTime.now().millisecondsSinceEpoch,
    });
  }

  void _applyRemote(PublicMatch doc, String id) {
    if (doc.encodedSession == _lastAppliedEncoded) return;
    final r = MatchCodec.decode(doc.encodedSession);
    if (r is! SessionApplied) return;
    _lastAppliedEncoded = doc.encodedSession;
    session = r.session;
    try {
      matchStore.save(id, r.session);
      savedMatches = matchStore.list();
    } catch (_) {}
  }

  void _handBackScoring() {
    final id = secondPhoneMatchId, s = _secondPhoneSession;
    scoringAsSecondPhone = false;
    secondPhoneMatchId = null;
    _secondPhoneSession = null;
    _claimSeen = false;
    if (id != null && s != null && publicDir.sharingEnabled) publicDir.shareMatchAsScorer(id, s, '');
  }

  /// Camera phone: lets the account with this username score the open match from another phone.
  Future<void> addSecondScorer(String username) async {
    final uid = _uid, id = activeMatchId, s = session;
    if (uid == null) return _scorerMsg('Sign in first.');
    if (!publicDir.available) return _scorerMsg('Online features are not available.');
    if (id == null || s == null) return _scorerMsg('Open the match first.');
    if (!publicDir.sharingEnabled) return _scorerMsg('Turn on sharing in Account first.');
    final problem = Usernames.problem(username);
    if (problem != null) return _scorerMsg(problem);
    try {
      final hit = await publicDir.findUsername(username);
      if (hit == null) return _scorerMsg('No account has that username.');
      if (hit.$1 == uid) return _scorerMsg('That is your own username.');
      _shareMatch(id, s); // makes sure the public copy exists before it is updated
      final err = await publicDir.setMatchScorer(publicDocId(uid, id), hit.$1, hit.$2);
      if (err == null) {
        secondScorerName = hit.$2;
        _scorerMsg(null);
      } else {
        _scorerMsg('Could not add the scorer. Try again in a moment.');
      }
    } catch (_) {
      _scorerMsg('Could not look that username up. Check your connection.');
    }
  }

  void _scorerMsg(String? m) {
    secondScorerMessage = m;
    notifyListeners();
  }

  Future<void> removeSecondScorer() async {
    final uid = _uid, id = activeMatchId;
    if (uid == null || id == null) return;
    final err = await publicDir.setMatchScorer(publicDocId(uid, id), '', '');
    if (err == null) {
      secondScorerName = null;
      otherPhoneScoring = false;
      notifyListeners();
    }
  }

  /// The camera phone takes scoring back; the other phone sees this and stops.
  void takeBackScoring() {
    final id = activeMatchId, s = session;
    if (id == null || s == null) return;
    otherPhoneScoring = false;
    _lastRemoteAt = 0;
    _shareMatch(id, s);
    notifyListeners();
  }

  /// Second phone: starts scoring a match the owner invited this account to score. Nothing is saved here.
  String? scoreAsSecondPhone(PublicMatch match) {
    final uid = _uid;
    if (uid == null || match.scorerUid != uid) return 'You were not added as a scorer for this match.';
    final s = match.session;
    if (s == null) return 'That match could not be loaded.';
    scoringAsSecondPhone = true;
    secondPhoneMatchId = match.docId;
    _secondPhoneSession = s;
    _claimSeen = false;
    _lastAppliedEncoded = match.encodedSession;
    activeMatchId = match.docId;
    session = s;
    message = null;
    _restartWatch();
    _shareMatch(match.docId, s); // claims the match, so the camera phone switches to full screen
    notifyListeners();
    return null;
  }

  // ---------------------------------------------------------------- tournaments
  MatchSession? sessionOf(Fixture f) {
    final id = f.matchId;
    if (id == null) return null;
    return savedMatches.where((m) => m.id == id).firstOrNull?.session;
  }

  Tournament? tournamentById(String id) => tournaments.where((t) => t.id == id).firstOrNull;

  void _saveTournament(Tournament t) {
    tournamentStore.save(t);
    sync.markItemPending(t.id, EntityType.tournament);
    final u = _uid;
    if (u != null) publicDir.shareTournament(u, t);
    tournaments = tournamentStore.list();
    notifyListeners();
  }

  void updateTournament(String id, Tournament Function(Tournament) change) {
    final cur = tournamentById(id);
    if (cur == null) return;
    _saveTournament(change(cur));
  }

  Tournament _copy(Tournament t, {List<Fixture>? fixtures, Map<String, TableAdjustment>? adjustments}) => Tournament(
        id: t.id, name: t.name, overs: t.overs, freeHit: t.freeHit, teams: t.teams, fixtures: fixtures ?? t.fixtures,
        adjustments: adjustments ?? t.adjustments, venue: t.venue, startDate: t.startDate, endDate: t.endDate, ballsPerOver: t.ballsPerOver,
        widePenaltyRuns: t.widePenaltyRuns, noBallPenaltyRuns: t.noBallPenaltyRuns, playersPerTeam: t.playersPerTeam,
        lastBatterCanBatAlone: t.lastBatterCanBatAlone, wicketsPerInnings: t.wicketsPerInnings, juniorMatch: t.juniorMatch, format: t.format, groups: t.groups,
      );

  Fixture _fx(Fixture f, {String? matchId, bool? noResult, Object? winner = #keep}) => Fixture(
        number: f.number, teamAId: f.teamAId, teamBId: f.teamBId, matchId: matchId ?? f.matchId, stage: f.stage,
        noResult: noResult ?? f.noResult, winnerOverride: identical(winner, #keep) ? f.winnerOverride : winner as String?,
        scheduledDate: f.scheduledDate, scheduledTime: f.scheduledTime, venue: f.venue,
      );

  /// Returns an error message or the new tournament id prefixed with "ok:".
  String createTournament({
    required String name, required int overs, required bool freeHit, required List<String> teamIds, required String format,
    String venue = '', String startDate = '', String endDate = '', int ballsPerOver = 6, int widePenalty = 1, int noBallPenalty = 1,
    int playersPerTeam = 11, bool lastBatterCanBatAlone = false, int wickets = 0, bool junior = false,
    List<List<String>> groups = const [],
  }) {
    final clean = name.trim();
    if (clean.isEmpty) return 'Tournament name cannot be blank.';
    if (overs < 1 || overs > 50) return 'Overs per innings must be between 1 and 50.';
    if (ballsPerOver < 1 || ballsPerOver > 12) return 'Balls per over must be between 1 and 12.';
    if (teamIds.length < 2) return 'Select at least 2 teams.';
    if (startDate.isNotEmpty && DateTime.tryParse(startDate) == null) return 'Start date must be in YYYY-MM-DD format.';
    if (endDate.isNotEmpty && DateTime.tryParse(endDate) == null) return 'End date must be in YYYY-MM-DD format.';
    if (startDate.isNotEmpty && endDate.isNotEmpty && endDate.compareTo(startDate) < 0) return 'End date cannot be before the start date.';
    if (format == 'Knockout' && teamIds.length.isOdd) return 'Knockout format currently requires an even number of teams.';
    final grouped = groups.isNotEmpty;
    if (grouped) {
      final all = [for (final g in groups) ...g];
      if (!format.endsWith('ound robin')) return 'Groups work with round robin formats only.';
      if (groups.length < 2 || groups.length > Tournament.maxGroups) return 'Choose between 2 and ${Tournament.maxGroups} groups.';
      if (groups.any((g) => g.length < 2)) return 'Every group needs at least 2 teams.';
      if (all.length != teamIds.length || all.toSet().length != all.length || !teamIds.every(all.contains)) return 'Put every team in exactly one group.';
    }
    final selected = teams.where((t) => teamIds.contains(t.id)).toList();
    List<(String, String)> pairs;
    try {
      pairs = grouped
          ? _groupPairs(groups, format == 'Double round robin')
          : switch (format) {
        'Knockout' => [for (var i = 0; i + 1 < teamIds.length; i += 2) (teamIds[i], teamIds[i + 1])],
        'Double round robin' => FixtureGenerator.roundRobin(teamIds, true),
        _ => FixtureGenerator.roundRobin(teamIds, false),
      };
    } on ArgumentError catch (e) {
      return '${e.message}';
    }
    final id = 'n${DateTime.now().millisecondsSinceEpoch}';
    _saveTournament(Tournament(
      id: id, name: clean, overs: overs, freeHit: freeHit,
      teams: selected.map((t) => TournamentTeam(t.id, t.name)).toList(),
      fixtures: [
        for (var i = 0; i < pairs.length; i++)
          Fixture(
              number: i + 1,
              teamAId: pairs[i].$1,
              teamBId: pairs[i].$2,
              stage: format == 'Knockout' ? TournamentLogic.knockoutStage(teamIds.length, i) : Stage.league),
      ],
      venue: venue.trim(), startDate: startDate.trim(), endDate: endDate.trim(), ballsPerOver: ballsPerOver, widePenaltyRuns: widePenalty,
      noBallPenaltyRuns: noBallPenalty, playersPerTeam: playersPerTeam, lastBatterCanBatAlone: lastBatterCanBatAlone, wicketsPerInnings: wickets,
      juniorMatch: junior, format: format, groups: groups,
    ));
    return 'ok:$id';
  }

  /// Round robin inside each group, taking one match from each group in turn.
  List<(String, String)> _groupPairs(List<List<String>> groups, bool twice) {
    final lists = [for (final g in groups) FixtureGenerator.roundRobin(g, twice)];
    final longest = lists.fold<int>(0, (a, l) => max(a, l.length));
    return [
      for (var i = 0; i < longest; i++)
        for (final l in lists)
          if (i < l.length) l[i],
    ];
  }

  void deleteTournament(String id) {
    final u = _uid;
    if (u != null) publicDir.unshareTournament(u, id);
    tournamentStore.delete(id);
    sync.markItemPending(id, EntityType.tournament, isDelete: true);
    tournaments = tournamentStore.list();
    notifyListeners();
  }

  void setNoResult(String tid, int number, bool value) => updateTournament(
      tid, (t) => _copy(t, fixtures: [for (final f in t.fixtures) f.number == number ? _fx(f, noResult: value, winner: null) : f]));

  void setWinnerOverride(String tid, int number, String? winnerTeamId) =>
      updateTournament(tid, (t) => _copy(t, fixtures: [for (final f in t.fixtures) f.number == number ? _fx(f, winner: winnerTeamId) : f]));

  void addFixtures(String tid, List<Fixture> add) => updateTournament(tid, (t) => _copy(t, fixtures: [...t.fixtures, ...add]));

  /// Checks date (YYYY-MM-DD) and time (HH:MM, 24-hour); both optional.
  String? _checkSchedule(String date, String time) {
    if (date.isNotEmpty && DateTime.tryParse(date) == null) return 'Enter the date as YYYY-MM-DD.';
    if (time.isNotEmpty && !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(time)) return 'Enter the time as HH:MM in 24-hour format.';
    return null;
  }

  /// Adds a fixture ([number] null) or changes an existing one's schedule. Returns an error or null.
  String? saveFixture(String tid, {int? number, String teamAId = '', String teamBId = '', String date = '', String time = '', String venue = ''}) {
    final t = tournamentById(tid);
    if (t == null) return 'Tournament not found.';
    final d = date.trim(), tm = time.trim(), v = venue.trim();
    final err = _checkSchedule(d, tm);
    if (err != null) return err;
    if (number == null) {
      if (teamAId == teamBId || !t.teams.any((x) => x.id == teamAId) || !t.teams.any((x) => x.id == teamBId)) return 'Choose two different teams.';
      if (t.hasGroups && t.groupOf(teamAId) != t.groupOf(teamBId)) return 'Choose two teams from the same group.';
      final next = t.fixtures.fold<int>(0, (a, f) => max(a, f.number)) + 1;
      addFixtures(tid, [Fixture(number: next, teamAId: teamAId, teamBId: teamBId, scheduledDate: d, scheduledTime: tm, venue: v)]);
    } else {
      final old = t.fixtures.where((f) => f.number == number).firstOrNull;
      if (old == null) return 'Fixture not found.';
      final a = teamAId.isEmpty ? old.teamAId : teamAId, b = teamBId;
      // A fixture that already has a match keeps its teams.
      final changed = old.matchId == null && (a != old.teamAId || b != old.teamBId);
      if (changed) {
        if (a == b || !t.teams.any((x) => x.id == a) || !t.teams.any((x) => x.id == b)) return 'Choose two different teams.';
        if (old.stage == Stage.league && t.hasGroups && t.groupOf(a) != t.groupOf(b)) return 'Choose two teams from the same group.';
      }
      updateTournament(tid, (t) => _copy(t, fixtures: [
            for (final f in t.fixtures)
              f.number != number
                  ? f
                  : Fixture(
                      number: f.number, teamAId: changed ? a : f.teamAId, teamBId: changed ? b : f.teamBId, matchId: f.matchId, stage: f.stage,
                      noResult: f.noResult, winnerOverride: changed ? null : f.winnerOverride, scheduledDate: d, scheduledTime: tm, venue: v),
          ]));
    }
    return null;
  }

  /// Player stats from the matches linked to one tournament.
  List<PlayerStats> tournamentStats(Tournament t) {
    final ids = t.fixtures.map((f) => f.matchId).whereType<String>().toSet();
    return StatsCalculator.compute(
      myMatchInputs.where((m) => ids.contains(m.id)).toList(),
      const [],
      StatsFilter(teamNames: t.teams.map((x) => x.name).toSet()),
    );
  }

  // ---------------------------------------------------------------- public teams in setup
  /// Other people's public teams; an empty query lists the newest.
  Future<List<PublicTeam>> searchPublicTeams(String query) async {
    if (!publicDir.available) return [];
    final mine = _uid;
    return (await publicDir.searchTeams(query)).where((t) => t.ownerUid != mine).toList();
  }

  static String importedTeamId(PublicTeam t) =>
      '${RegisteredTeam.importedPrefix}${t.docId.replaceAll('_', '-').replaceAll(RegExp(r'[^A-Za-z0-9-]'), '')}';

  /// Saves a local copy of a public team so it can be used in a match or tournament.
  /// The copy keeps the team's and players' ids, and is never shared or synced as your own.
  RegisteredTeam? importPublicTeam(PublicTeam team) {
    final kept = [for (var i = 0; i < team.players.length; i++) if (team.players[i].trim().isNotEmpty) i];
    if (kept.length < 2) return null;
    final copy = RegisteredTeam(
      importedTeamId(team),
      team.name,
      [for (final i in kept) team.players[i].trim()],
      code: team.code,
      playerCodes: [for (final i in kept) i < team.playerCodes.length ? team.playerCodes[i] : ''],
    );
    try {
      teamStore.save(copy);
      final logo = team.logoBase64;
      if (logo != null) images.writeBase64('team_${copy.id}', logo.replaceAll(RegExp(r'\s'), ''), 0);
    } catch (_) {
      return null;
    }
    refresh();
    return teams.where((t) => t.id == copy.id).firstOrNull;
  }

  void removeFixture(String tid, int number) =>
      updateTournament(tid, (t) => _copy(t, fixtures: t.fixtures.where((f) => f.number != number).toList()));

  void setAdjustment(String tid, String teamId, int points, double? nrr) => updateTournament(tid, (t) {
        final m = {...t.adjustments};
        if (points == 0 && nrr == null) {
          m.remove(teamId);
        } else {
          m[teamId] = TableAdjustment(points, nrr);
        }
        return _copy(t, adjustments: m);
      });

  String? _startingTournament;
  int? _startingFixture;

  /// Opens the match for a fixture, or sets one up (returns error / null; sets [pendingSetup]).
  String? startFixture(String tid, int number, {required bool teamBBatsFirst}) {
    final t = tournamentById(tid);
    final f = t?.fixtures.where((x) => x.number == number).firstOrNull;
    if (t == null || f == null) return 'Fixture not found.';
    RegisteredTeam? saved(String id) => teams.where((x) => x.id == id).firstOrNull;
    String nameOf(String id) => t.teams.where((x) => x.id == id).firstOrNull?.name ?? 'Team';
    final a = saved(f.teamAId), b = saved(f.teamBId);
    final err = prepareMatch(
      savedA: a, savedB: b, nameA: nameOf(f.teamAId), nameB: nameOf(f.teamBId), overs: t.overs, ballsPerOver: t.ballsPerOver,
      widePenalty: t.widePenaltyRuns, noBallPenalty: t.noBallPenaltyRuns, playersPerTeam: t.playersPerTeam, freeHit: t.freeHit,
      lastBatterCanBatAlone: t.lastBatterCanBatAlone, maxWickets: t.wicketsPerInnings > 0 ? t.wicketsPerInnings : null, teamBFirst: teamBBatsFirst,
      details: MatchDetails(venue: f.venue.trim().isNotEmpty ? f.venue : t.venue, type: MatchType.tournament, tournamentName: t.name),
    );
    if (err == null) {
      _startingTournament = tid;
      _startingFixture = number;
    }
    return err;
  }

  void _linkPendingFixture(String matchId) {
    final tid = _startingTournament, n = _startingFixture;
    if (tid == null || n == null) return;
    updateTournament(tid, (t) => _copy(t, fixtures: [for (final f in t.fixtures) f.number == n ? _fx(f, matchId: matchId) : f]));
    _startingTournament = null;
    _startingFixture = null;
  }

  String tournamentShareText(Tournament t) => TournamentText.build(t, sessionOf);


  // ---------------------------------------------------------------- manual scores, clubs, profile, stats
  void saveManualEntry(ManualEntry e) {
    manualStore.save(e);
    sync.markItemPending(e.id, EntityType.manualEntry);
    refresh();
  }

  void deleteManualEntry(String id) {
    manualStore.delete(id);
    sync.markItemPending(id, EntityType.manualEntry, isDelete: true);
    refresh();
  }

  String? saveClub({String? id, required String name, required List<String> teamNames}) {
    final clean = name.trim();
    if (clean.isEmpty) return 'Club name cannot be blank.';
    if (teamNames.isEmpty) return 'Pick at least one team.';
    final cid = id ?? 'c${DateTime.now().millisecondsSinceEpoch}';
    clubStore.save(Club(cid, clean, teamNames));
    sync.markItemPending(cid, EntityType.club);
    refresh();
    return null;
  }

  void deleteClub(String id) {
    clubStore.delete(id);
    sync.markItemPending(id, EntityType.club, isDelete: true);
    refresh();
  }

  List<MatchInput> get myMatchInputs => [for (final m in savedMatches) MatchInput(m.session, m.lastModified, m.id)];

  // Profile name + photo stay on this phone only (never synced or shared), like the Kotlin app.
  String get profileName => prefs.getString('profile_name') ?? '';
  File get _profilePhoto => File('$rootPath/profile_photo.jpg');
  File? get profilePhoto => _profilePhoto.existsSync() ? _profilePhoto : null;

  void saveProfileName(String name) {
    prefs.setString('profile_name', name.trim());
    notifyListeners();
  }

  void saveProfilePhoto(List<int> bytes) {
    _profilePhoto.writeAsBytesSync(bytes);
    imageCache.clear();
    notifyListeners();
  }

  void removeProfilePhoto() {
    if (_profilePhoto.existsSync()) _profilePhoto.deleteSync();
    imageCache.clear();
    notifyListeners();
  }

  // ---------------------------------------------------------------- account
  String? accountMessage;
  bool accountBusy = false;

  Future<void> _run(Future<void> Function() job, {String? ok}) async {
    accountBusy = true;
    accountMessage = null;
    notifyListeners();
    try {
      await job();
      accountMessage = ok;
    } catch (e) {
      accountMessage = e is _Readable ? e.message : friendlyError(e);
    }
    accountBusy = false;
    notifyListeners();
  }

  Future<void> signIn(String email, String pw) => _run(() async {
        _signingIn = true;
        try {
          await auth.signIn(email.trim(), pw);
          await _afterSignIn();
        } finally {
          _signingIn = false;
        }
      });
  Future<void> signUp(String email, String pw) => _run(() async {
        _signingIn = true;
        try {
          await auth.signUp(email.trim(), pw);
          await _afterSignIn();
        } finally {
          _signingIn = false;
        }
      });
  Future<void> signInGoogle() => _run(() async {
        _signingIn = true;
        try {
          final user = await auth.signInWithGoogle();
          // Use the Google account's name as the profile name, unless one was already chosen on this phone.
          final googleName = user.displayName?.trim() ?? '';
          if (profileName.isEmpty && googleName.isNotEmpty) saveProfileName(googleName);
          await _afterSignIn();
        } finally {
          _signingIn = false;
        }
      });

  /// True while a sign-in button is running its own sync, so [_onAuth] does not start a second one.
  bool _signingIn = false;
  String? _autoSyncedFor;

  /// Uploads what is on this phone, then downloads everything saved in the account
  /// (matches, teams, tournaments, clubs, past scores, photos), so a returning user gets it all back.
  Future<void> _afterSignIn() async {
    _autoSyncedFor = _uid;
    sync.queueAllLocalDataForSync();
    shareEverything();
    await refreshUsername();
    final err = await sync.performSync();
    refresh();
    if (err != null) throw _Readable('Signed in, but your data could not be synced yet: $err');
  }

  Future<void> signOut() => _run(() async {
        await auth.signOut();
        myUsername = null;
      });
  Future<void> resetPassword(String email) => _run(() => auth.sendPasswordReset(email.trim()), ok: 'Password reset email sent.');
  Future<void> deleteAccount() => _run(() => auth.deleteAccount(), ok: 'Account deleted.');
  Future<void> syncNow() => _run(() async {
        final err = await sync.performSync();
        if (err != null) throw _Readable(err);
        refresh();
      }, ok: 'Sync completed successfully.');
}

/// An error whose message is already written for the person using the app.
class _Readable implements Exception {
  _Readable(this.message);
  final String message;
}
