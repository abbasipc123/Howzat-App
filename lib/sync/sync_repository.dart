import '../core/friendly_error.dart';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../data/stores.dart';
import '../domain/codec.dart';
import '../domain/session.dart';
import '../domain/tournament.dart';
import 'auth_repository.dart';

enum EntityType { match, team, tournament, club, manualEntry, image }

class PendingSyncItem {
  PendingSyncItem(this.id, this.type, {this.isDelete = false, int? timestamp}) : timestamp = timestamp ?? DateTime.now().millisecondsSinceEpoch;
  final String id;
  final EntityType type;
  final bool isDelete;
  final int timestamp;
}

/// extras/pending_sync.json - one "id|TYPE|isDelete|timestamp" line per item (same as Kotlin).
class PendingSyncStore {
  PendingSyncStore(this.file);
  final File file;

  List<PendingSyncItem> list() {
    if (!file.existsSync()) return [];
    final out = <PendingSyncItem>[];
    for (final l in file.readAsLinesSync()) {
      final p = l.split('|');
      if (p.length < 4) continue;
      try {
        out.add(PendingSyncItem(p[0], EntityType.values.firstWhere((t) => t.name.toUpperCase() == p[1].replaceAll('_', '')),
            isDelete: p[2] == '1', timestamp: int.parse(p[3])));
      } catch (_) {}
    }
    return out;
  }

  static String _wire(EntityType t) => switch (t) {
        EntityType.match => 'MATCH',
        EntityType.team => 'TEAM',
        EntityType.tournament => 'TOURNAMENT',
        EntityType.club => 'CLUB',
        EntityType.manualEntry => 'MANUAL_ENTRY',
        EntityType.image => 'IMAGE',
      };

  void _write(List<PendingSyncItem> items) {
    file.parent.createSync(recursive: true);
    final text = items.map((i) => '${i.id}|${_wire(i.type)}|${i.isDelete ? 1 : 0}|${i.timestamp}\n').join();
    final tmp = File('${file.path}.tmp')..writeAsStringSync(text, flush: true);
    try {
      tmp.renameSync(file.path);
    } catch (_) {
      if (file.existsSync()) file.deleteSync();
      tmp.renameSync(file.path);
    }
  }

  void markPending(String id, EntityType type, {bool isDelete = false}) {
    final rest = list().where((i) => !(i.id == id && i.type == type)).toList();
    _write([...rest, PendingSyncItem(id, type, isDelete: isDelete)]);
  }

  void removeAll(List<PendingSyncItem> items) {
    final gone = items.map((i) => '${i.id}/${i.type.name}').toSet();
    _write(list().where((i) => !gone.contains('${i.id}/${i.type.name}')).toList());
  }
}

enum SyncState { synced, pending, syncing, error }

class SyncStatus {
  const SyncStatus({this.state = SyncState.synced, this.lastSyncTime, this.message, this.pendingCount = 0});
  final SyncState state;
  final int? lastSyncTime;
  final String? message;
  final int pendingCount;

  String get label => switch (state) {
        SyncState.synced => lastSyncTime != null ? 'Synced' : 'Ready to sync',
        SyncState.pending => 'Sync pending ($pendingCount)',
        SyncState.syncing => 'Syncing...',
        SyncState.error => message ?? 'Sync failed',
      };
}

/// Cloud sync. Writes/reads exactly the same documents as SyncRepository.kt:
///   users/{uid}/{matches|teams|tournaments|clubs|manual_entries|images}/{id}
class SyncRepository extends ChangeNotifier {
  SyncRepository({
    required this.auth,
    required this.matches,
    required this.teams,
    required this.tournaments,
    required this.clubs,
    required this.manual,
    required this.images,
    required this.pending,
    required this.firestoreAvailable,
    this.onDataChanged,
  }) {
    _updatePending();
  }

  final AuthRepository auth;
  final FileMatchStore matches;
  final TeamStore teams;
  final TournamentStore tournaments;
  final ClubStore clubs;
  final ManualEntryStore manual;
  final ImageFiles images;
  final PendingSyncStore pending;
  final bool firestoreAvailable;
  final VoidCallback? onDataChanged;

  SyncStatus _status = const SyncStatus();
  SyncStatus get status => _status;

  FirebaseFirestore? get _db => firestoreAvailable ? FirebaseFirestore.instance : null;

  void _set(SyncStatus s) {
    _status = s;
    notifyListeners();
  }

  void markItemPending(String id, EntityType type, {bool isDelete = false}) {
    try {
      pending.markPending(id, type, isDelete: isDelete);
      _updatePending();
    } catch (_) {}
  }

  void queueAllLocalDataForSync() {
    try {
      for (final m in matches.list()) {
        pending.markPending(m.id, EntityType.match);
      }
      for (final t in teams.list().where((t) => !t.isImported)) {
        pending.markPending(t.id, EntityType.team);
      }
      for (final t in tournaments.list()) {
        pending.markPending(t.id, EntityType.tournament);
      }
      for (final c in clubs.list()) {
        pending.markPending(c.id, EntityType.club);
      }
      for (final e in manual.list()) {
        pending.markPending(e.id, EntityType.manualEntry);
      }
      for (final k in images.keys()) {
        pending.markPending(k, EntityType.image);
      }
      _updatePending();
    } catch (_) {}
  }

  void _updatePending() {
    final n = pending.list().length;
    final st = _status.state == SyncState.syncing ? SyncState.syncing : (n > 0 ? SyncState.pending : SyncState.synced);
    _status = SyncStatus(state: st, lastSyncTime: _status.lastSyncTime, message: _status.message, pendingCount: n);
    notifyListeners();
  }

  static String _col(EntityType t) => switch (t) {
        EntityType.match => 'matches',
        EntityType.team => 'teams',
        EntityType.tournament => 'tournaments',
        EntityType.club => 'clubs',
        EntityType.manualEntry => 'manual_entries',
        EntityType.image => 'images',
      };

  /// Returns null on success, or an error message.
  Future<String?> performSync() async {
    final user = auth.currentUser;
    if (user == null) return 'Not logged in.';
    final db = _db;
    if (db == null) return 'Firebase Firestore is not initialized.';

    _set(SyncStatus(state: SyncState.syncing, lastSyncTime: _status.lastSyncTime, message: 'Syncing...', pendingCount: _status.pendingCount));
    try {
      final userDoc = db.collection('users').doc(user.uid);

      final uploaded = <PendingSyncItem>[];
      for (final item in pending.list()) {
        final ref = userDoc.collection(_col(item.type)).doc(item.id);
        if (item.isDelete) {
          await ref.set({'deleted': true, 'lastModified': item.timestamp}, SetOptions(merge: true));
          uploaded.add(item);
        } else {
          final map = _encode(item.id, item.type);
          if (map != null) {
            await ref.set(map, SetOptions(merge: true));
            uploaded.add(item);
          }
        }
      }
      pending.removeAll(uploaded);

      for (final (col, type) in [
        ('matches', EntityType.match),
        ('teams', EntityType.team),
        ('tournaments', EntityType.tournament),
        ('clubs', EntityType.club),
        ('manual_entries', EntityType.manualEntry),
        ('images', EntityType.image),
      ]) {
        await _download(userDoc, col, type);
      }
      onDataChanged?.call();

      final remaining = pending.list().length;
      _set(SyncStatus(
        state: remaining > 0 ? SyncState.pending : SyncState.synced,
        lastSyncTime: DateTime.now().millisecondsSinceEpoch,
        pendingCount: remaining,
      ));
      return null;
    } catch (e) {
      _set(SyncStatus(state: SyncState.error, lastSyncTime: _status.lastSyncTime, message: friendlyError(e), pendingCount: _status.pendingCount));
      return friendlyError(e);
    }
  }

  Map<String, dynamic>? _encode(String id, EntityType type) {
    switch (type) {
      case EntityType.match:
        final saved = matches.list().where((m) => m.id == id).firstOrNull;
        if (saved == null) return null;
        return {'id': saved.id, 'encodedSession': MatchCodec.encode(saved.session), 'lastModified': saved.lastModified, 'deleted': false};
      case EntityType.team:
        final t = teams.load(id);
        if (t == null) return null;
        return {
          'id': t.id,
          'name': t.name,
          'players': t.players,
          'code': t.code,
          'playerCodes': List.generate(t.players.length, (i) => t.playerCode(i)),
          'lastModified': DateTime.now().millisecondsSinceEpoch,
          'deleted': false,
        };
      case EntityType.tournament:
        final t = tournaments.load(id);
        if (t == null) return null;
        return {
          'id': t.id,
          'name': t.name,
          'overs': t.overs,
          'freeHit': t.freeHit,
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
          'teams': t.teams.map((x) => {'id': x.id, 'name': x.name}).toList(),
          'fixtures': t.fixtures
              .map((f) => {
                    'number': f.number,
                    'teamAId': f.teamAId,
                    'teamBId': f.teamBId,
                    'matchId': f.matchId ?? '-',
                    'stage': f.stage,
                    'noResult': f.noResult,
                    'winnerOverride': f.winnerOverride ?? '-',
                    'scheduledDate': f.scheduledDate,
                    'scheduledTime': f.scheduledTime,
                    'venue': f.venue,
                  })
              .toList(),
          'adjustments': t.adjustments.map((k, a) => MapEntry(k, {'points': a.points, 'netRunRate': a.netRunRate ?? -9999.0})),
          'lastModified': DateTime.now().millisecondsSinceEpoch,
          'deleted': false,
        };
      case EntityType.club:
        final c = clubs.list().where((x) => x.id == id).firstOrNull;
        if (c == null) return null;
        return {'id': c.id, 'name': c.name, 'teamNames': c.teamNames, 'lastModified': DateTime.now().millisecondsSinceEpoch, 'deleted': false};
      case EntityType.image:
        final data = images.readBase64(id);
        if (data == null) return null;
        return {'id': id, 'data': data, 'lastModified': images.lastModified(id), 'deleted': false};
      case EntityType.manualEntry:
        final e = manual.list().where((x) => x.id == id).firstOrNull;
        if (e == null) return null;
        return {
          'id': e.id, 'playerName': e.playerName, 'teamName': e.teamName, 'opponent': e.opponent, 'timeMillis': e.timeMillis,
          'batted': e.batted, 'runs': e.runs, 'balls': e.balls, 'fours': e.fours, 'sixes': e.sixes, 'notOut': e.notOut,
          'bowled': e.bowled, 'ballsBowled': e.ballsBowled, 'maidens': e.maidens, 'runsConceded': e.runsConceded,
          'wickets': e.wickets, 'lastModified': e.timeMillis, 'deleted': false,
        };
    }
  }

  Future<void> _download(DocumentReference<Map<String, dynamic>> userDoc, String col, EntityType type) async {
    final snap = await userDoc.collection(col).get();
    for (final doc in snap.docs) {
      final data = doc.data();
      final id = doc.id;
      final deleted = data['deleted'] == true;
      final remoteModified = (data['lastModified'] as num?)?.toInt() ?? 0;
      if (deleted) {
        _deleteLocal(id, type);
        continue;
      }
      final local = _localModified(id, type);
      final newer = type == EntityType.image ? remoteModified > local : remoteModified >= local;
      if (newer) _apply(id, type, data);
    }
  }

  int _localModified(String id, EntityType type) => switch (type) {
        EntityType.match => matches.list().where((m) => m.id == id).firstOrNull?.lastModified ?? 0,
        EntityType.team => teams.load(id) != null ? 1 : 0,
        EntityType.tournament => tournaments.load(id) != null ? 1 : 0,
        EntityType.club => clubs.list().any((c) => c.id == id) ? 1 : 0,
        EntityType.manualEntry => manual.list().where((e) => e.id == id).firstOrNull?.timeMillis ?? 0,
        EntityType.image => images.lastModified(id),
      };

  void _deleteLocal(String id, EntityType type) {
    switch (type) {
      case EntityType.match:
        matches.delete(id);
      case EntityType.team:
        teams.delete(id);
        images.delete('team_$id');
      case EntityType.tournament:
        tournaments.delete(id);
      case EntityType.club:
        clubs.delete(id);
      case EntityType.manualEntry:
        manual.delete(id);
      case EntityType.image:
        images.delete(id);
    }
  }

  List<String> _strings(Object? v) => v is List ? v.whereType<String>().toList() : <String>[];

  void _apply(String id, EntityType type, Map<String, dynamic> d) {
    switch (type) {
      case EntityType.match:
        final enc = d['encodedSession'];
        if (enc is! String) return;
        final r = MatchCodec.decode(enc);
        if (r is SessionApplied) {
          try {
            matches.save(id, r.session);
          } catch (_) {}
        }
      case EntityType.team:
        final name = d['name'];
        if (name is! String) return;
        final players = _strings(d['players']);
        final remoteCode = (d['code'] as String?) ?? '';
        final remoteCodes = d['playerCodes'] is List ? (d['playerCodes'] as List).map((e) => e is String ? e : '').toList() : <String>[];
        final local = teams.load(id);
        final code = remoteCode.isNotEmpty ? remoteCode : (local?.code ?? '');
        final byName = <String, String>{};
        if (local != null) {
          for (var i = 0; i < local.players.length; i++) {
            if (local.playerCode(i).isNotEmpty) byName[local.players[i].toLowerCase()] = local.playerCode(i);
          }
        }
        final codes = [
          for (var i = 0; i < players.length; i++)
            (i < remoteCodes.length && remoteCodes[i].isNotEmpty) ? remoteCodes[i] : (byName[players[i].toLowerCase()] ?? ''),
        ];
        teams.save(RegisteredTeam(id, name, players, code: code, playerCodes: codes.every((c) => c.isEmpty) ? const [] : codes));
      case EntityType.tournament:
        final name = d['name'];
        if (name is! String) return;
        int i(String k, int def) => (d[k] as num?)?.toInt() ?? def;
        final teamsList = (d['teams'] is List ? d['teams'] as List : const [])
            .whereType<Map>()
            .map((m) => TournamentTeam('${m['id'] ?? ''}', '${m['name'] ?? ''}'))
            .toList();
        final fixtures = (d['fixtures'] is List ? d['fixtures'] as List : const []).whereType<Map>().map((f) {
          String? opt(Object? v) => (v is String && v != '-') ? v : null;
          return Fixture(
            number: (f['number'] as num?)?.toInt() ?? 1,
            teamAId: '${f['teamAId'] ?? ''}',
            teamBId: '${f['teamBId'] ?? ''}',
            matchId: opt(f['matchId']),
            stage: (f['stage'] as String?) ?? Stage.league,
            noResult: f['noResult'] == true,
            winnerOverride: opt(f['winnerOverride']),
            scheduledDate: (f['scheduledDate'] as String?) ?? '',
            scheduledTime: (f['scheduledTime'] as String?) ?? '',
            venue: (f['venue'] as String?) ?? '',
          );
        }).toList();
        final adj = <String, TableAdjustment>{};
        if (d['adjustments'] is Map) {
          (d['adjustments'] as Map).forEach((k, v) {
            if (v is Map) {
              final nrr = (v['netRunRate'] as num?)?.toDouble();
              adj['$k'] = TableAdjustment((v['points'] as num?)?.toInt() ?? 0, (nrr != null && nrr != -9999.0) ? nrr : null);
            }
          });
        }
        tournaments.save(Tournament(
          id: id, name: name, overs: i('overs', 20), freeHit: d['freeHit'] == true, teams: teamsList, fixtures: fixtures, adjustments: adj,
          venue: (d['venue'] as String?) ?? '', startDate: (d['startDate'] as String?) ?? '', endDate: (d['endDate'] as String?) ?? '',
          ballsPerOver: i('ballsPerOver', 6), widePenaltyRuns: i('widePenaltyRuns', 1), noBallPenaltyRuns: i('noBallPenaltyRuns', 1),
          playersPerTeam: i('playersPerTeam', 11), lastBatterCanBatAlone: d['lastBatterCanBatAlone'] == true,
          wicketsPerInnings: i('wicketsPerInnings', 0), juniorMatch: d['juniorMatch'] == true, format: (d['format'] as String?) ?? 'Round robin', groups: Tournament.groupsFrom(d['groups']),
        ));
      case EntityType.club:
        final name = d['name'];
        if (name is! String) return;
        clubs.save(Club(id, name, _strings(d['teamNames'])));
      case EntityType.image:
        final enc = d['data'];
        if (enc is! String) return;
        images.writeBase64(id, enc, (d['lastModified'] as num?)?.toInt() ?? 0);
      case EntityType.manualEntry:
        int n(String k) => (d[k] as num?)?.toInt() ?? 0;
        manual.save(ManualEntry(
          id: id, playerName: (d['playerName'] as String?) ?? '', teamName: (d['teamName'] as String?) ?? '', opponent: (d['opponent'] as String?) ?? '',
          timeMillis: (d['timeMillis'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
          batted: d['batted'] == true, runs: n('runs'), balls: n('balls'), fours: n('fours'), sixes: n('sixes'), notOut: d['notOut'] == true,
          bowled: d['bowled'] == true, ballsBowled: n('ballsBowled'), maidens: n('maidens'), runsConceded: n('runsConceded'), wickets: n('wickets'),
        ));
    }
  }
}
