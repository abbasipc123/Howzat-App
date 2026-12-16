import 'dart:convert';
import 'dart:io';
import '../domain/codec.dart';
import '../domain/models.dart';
import '../domain/session.dart';
import '../domain/tournament.dart';

/// All file formats below are the SAME as the Kotlin app, so existing data on the phone is read as-is.
/// Root is Android's filesDir (path_provider: getApplicationSupportDirectory).

bool _safeId(String id) => id.isNotEmpty && RegExp(r'^[A-Za-z0-9\-]+$').hasMatch(id);
String _enc(String s) => MatchCodec.enc(s);
String _dec(String s) => MatchCodec.dec(s);

void _atomicWrite(File target, String text) {
  final temp = File('${target.path}.tmp');
  temp.parent.createSync(recursive: true);
  temp.writeAsStringSync(text, flush: true);
  try {
    temp.renameSync(target.path);
  } catch (_) {
    if (target.existsSync()) target.deleteSync();
    temp.renameSync(target.path);
  }
}

class SavedMatch {
  SavedMatch(this.id, this.session, this.lastModified);
  final String id;
  final MatchSession session;
  final int lastModified;
}

class FileMatchStore {
  FileMatchStore(this.dir) {
    dir.createSync(recursive: true);
  }
  final Directory dir;

  File _file(String id) => File('${dir.path}/$id.lcm');
  File _bak(String id) => File('${dir.path}/$id.bak');
  File _tmp(String id) => File('${dir.path}/$id.tmp');

  bool _readable(File f) {
    try {
      return f.existsSync() && MatchCodec.decode(f.readAsStringSync()) is SessionApplied;
    } catch (_) {
      return false;
    }
  }

  void _recover(String id) {
    final target = _file(id), backup = _bak(id);
    if (!backup.existsSync()) return;
    if (_readable(target)) {
      backup.deleteSync();
    } else if (_readable(backup)) {
      if (target.existsSync()) target.deleteSync();
      backup.renameSync(target.path);
    }
  }

  void save(String id, MatchSession session) {
    if (!_safeId(id)) throw ArgumentError('Bad match id.');
    _recover(id);
    final target = _file(id), temp = _tmp(id), backup = _bak(id);
    temp.writeAsStringSync(MatchCodec.encode(session), flush: true);
    if (target.existsSync()) {
      if (backup.existsSync()) backup.deleteSync();
      target.renameSync(backup.path);
    }
    temp.renameSync(target.path);
    if (backup.existsSync()) backup.deleteSync();
  }

  MatchSession? load(String id) {
    if (!_safeId(id)) return null;
    _recover(id);
    final f = _file(id);
    if (!f.existsSync()) return null;
    final r = MatchCodec.decode(f.readAsStringSync());
    return r is SessionApplied ? r.session : null;
  }

  List<SavedMatch> list() {
    if (!dir.existsSync()) return [];
    for (final e in dir.listSync().whereType<File>().where((f) => f.path.endsWith('.bak'))) {
      final id = e.uri.pathSegments.last.replaceAll('.bak', '');
      if (_safeId(id)) _recover(id);
    }
    final out = <SavedMatch>[];
    for (final f in dir.listSync().whereType<File>().where((f) => f.path.endsWith('.lcm'))) {
      final id = f.uri.pathSegments.last.replaceAll('.lcm', '');
      final s = load(id);
      if (s != null) out.add(SavedMatch(id, s, f.lastModifiedSync().millisecondsSinceEpoch));
    }
    out.sort((a, b) => b.lastModified.compareTo(a.lastModified));
    return out;
  }

  bool delete(String id) {
    if (!_safeId(id)) return false;
    _recover(id);
    final f = _file(id);
    final existed = f.existsSync();
    if (existed) f.deleteSync();
    if (_tmp(id).existsSync()) _tmp(id).deleteSync();
    if (_bak(id).existsSync()) _bak(id).deleteSync();
    return existed;
  }
}

class TeamStore {
  TeamStore(this.dir) {
    dir.createSync(recursive: true);
  }
  final Directory dir;
  File _file(String id) => File('${dir.path}/$id.lct');

  void save(RegisteredTeam t) {
    if (!_safeId(t.id)) throw ArgumentError('Bad team id.');
    final sb = StringBuffer('LCT1\nname|${_enc(t.name)}\n');
    if (t.code.isNotEmpty) sb.write('code|${t.code}\n');
    for (var i = 0; i < t.players.length; i++) {
      sb.write('player|${_enc(t.players[i])}');
      final c = t.playerCode(i);
      if (c.isNotEmpty) sb.write('|$c');
      sb.write('\n');
    }
    _atomicWrite(_file(t.id), sb.toString());
  }

  RegisteredTeam? load(String id) {
    if (!_safeId(id)) return null;
    final f = _file(id);
    if (!f.existsSync()) return null;
    try {
      final lines = const LineSplitter().convert(f.readAsStringSync()).where((l) => l.trim().isNotEmpty).toList();
      if (lines.isEmpty || lines.first != 'LCT1') return null;
      String? name;
      var code = '';
      final players = <String>[], codes = <String>[];
      for (final line in lines.skip(1)) {
        final p = line.split('|');
        final value = p.length > 1 ? _dec(p[1]) : '';
        switch (p[0]) {
          case 'name':
            name = value;
          case 'code':
            code = p.length > 1 ? p[1] : '';
          case 'player':
            players.add(value);
            codes.add(p.length > 2 ? p[2] : '');
          default:
            return null;
        }
      }
      if (name == null) return null;
      return RegisteredTeam(id, name, players, code: code, playerCodes: codes.every((c) => c.isEmpty) ? const [] : codes);
    } catch (_) {
      return null;
    }
  }

  List<RegisteredTeam> list() {
    if (!dir.existsSync()) return [];
    final out = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.lct'))
        .map((f) => load(f.uri.pathSegments.last.replaceAll('.lct', '')))
        .whereType<RegisteredTeam>()
        .toList();
    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }

  bool delete(String id) {
    if (!_safeId(id)) return false;
    final f = _file(id);
    if (!f.existsSync()) return false;
    f.deleteSync();
    return true;
  }
}

class ClubStore {
  ClubStore(this.file);
  final File file;

  List<Club> list() {
    if (!file.existsSync()) return [];
    final out = <Club>[];
    for (final l in file.readAsLinesSync()) {
      final f = l.split('|');
      if (f.length < 3 || f[0] != 'club') continue;
      out.add(Club(f[1], _dec(f[2]), f.skip(3).where((s) => s.isNotEmpty).map(_dec).toList()));
    }
    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }

  void _write(List<Club> clubs) => _atomicWrite(
      file, clubs.map((c) => ['club', c.id, _enc(c.name), ...c.teamNames.map(_enc)].join('|')).map((l) => '$l\n').join());

  void save(Club c) {
    if (!_safeId(c.id)) throw ArgumentError('Bad club id.');
    _write([...list().where((x) => x.id != c.id), c]);
  }

  bool delete(String id) {
    final all = list();
    final rest = all.where((c) => c.id != id).toList();
    if (rest.length == all.length) return false;
    _write(rest);
    return true;
  }
}

class ManualEntryStore {
  ManualEntryStore(this.file);
  final File file;

  List<ManualEntry> list() {
    if (!file.existsSync()) return [];
    final out = <ManualEntry>[];
    for (final l in file.readAsLinesSync()) {
      try {
        final f = l.split('|');
        if (f.length < 17 || f[0] != 'entry') continue;
        out.add(ManualEntry(
          id: f[1], playerName: _dec(f[2]), teamName: _dec(f[3]), opponent: _dec(f[4]), timeMillis: int.parse(f[5]),
          batted: f[6] == '1', runs: int.parse(f[7]), balls: int.parse(f[8]), fours: int.parse(f[9]), sixes: int.parse(f[10]),
          notOut: f[11] == '1', bowled: f[12] == '1', ballsBowled: int.parse(f[13]), maidens: int.parse(f[14]),
          runsConceded: int.parse(f[15]), wickets: int.parse(f[16]),
        ));
      } catch (_) {}
    }
    out.sort((a, b) => b.timeMillis.compareTo(a.timeMillis));
    return out;
  }

  void _write(List<ManualEntry> es) {
    String fl(bool b) => b ? '1' : '0';
    _atomicWrite(
        file,
        es
            .map((e) => ['entry', e.id, _enc(e.playerName), _enc(e.teamName), _enc(e.opponent), e.timeMillis, fl(e.batted), e.runs, e.balls, e.fours, e.sixes, fl(e.notOut), fl(e.bowled), e.ballsBowled, e.maidens, e.runsConceded, e.wickets].join('|'))
            .map((l) => '$l\n')
            .join());
  }

  void save(ManualEntry e) {
    if (!_safeId(e.id)) throw ArgumentError('Bad entry id.');
    _write([...list().where((x) => x.id != e.id), e]);
  }

  bool delete(String id) {
    final all = list();
    final rest = all.where((e) => e.id != id).toList();
    if (rest.length == all.length) return false;
    _write(rest);
    return true;
  }
}

class TournamentStore {
  TournamentStore(this.dir) {
    dir.createSync(recursive: true);
  }
  final Directory dir;
  File _file(String id) => File('${dir.path}/$id.lcn');

  void save(Tournament t) {
    if (!_safeId(t.id)) throw ArgumentError('Bad tournament id.');
    String fl(bool b) => b ? '1' : '0';
    final sb = StringBuffer('LCN3\n');
    sb.write('name|${_enc(t.name)}\n');
    sb.write('settings|${t.overs}|${fl(t.freeHit)}|${t.ballsPerOver}|${t.widePenaltyRuns}|${t.noBallPenaltyRuns}|${t.playersPerTeam}|${fl(t.lastBatterCanBatAlone)}|${t.wicketsPerInnings}|${fl(t.juniorMatch)}\n');
    sb.write('details|${_enc(t.venue)}|${_enc(t.startDate)}|${_enc(t.endDate)}\n');
    sb.write('format|${_enc(t.format)}\n');
    for (final tm in t.teams) {
      sb.write('team|${tm.id}|${_enc(tm.name)}\n');
    }
    for (final g in t.groups) {
      sb.write('group|${g.join(',')}\n');
    }
    for (final f in t.fixtures) {
      sb.write('fixture|${f.number}|${f.teamAId}|${f.teamBId}|${f.matchId ?? '-'}|${f.stage}|${fl(f.noResult)}|${f.winnerOverride ?? '-'}|${_enc(f.scheduledDate)}|${_enc(f.scheduledTime)}|${_enc(f.venue)}\n');
    }
    t.adjustments.forEach((id, a) => sb.write('adjust|$id|${a.points}|${a.netRunRate?.toString() ?? '-'}\n'));
    _atomicWrite(_file(t.id), sb.toString());
  }

  Tournament? load(String id) {
    if (!_safeId(id)) return null;
    final file = _file(id);
    if (!file.existsSync()) return null;
    try {
      final lines = const LineSplitter().convert(file.readAsStringSync()).where((l) => l.trim().isNotEmpty).toList();
      if (lines.isEmpty || !{'LCN1', 'LCN2', 'LCN3'}.contains(lines.first)) return null;
      String? name;
      int? overs;
      var freeHit = false, junior = false, lastAlone = false;
      var venue = '', start = '', end = '', format = 'Round robin';
      var bpo = 6, wide = 1, nb = 1, ppt = 11, wkts = 0;
      final teams = <TournamentTeam>[];
      final fixtures = <Fixture>[];
      final adj = <String, TableAdjustment>{};
      final groups = <List<String>>[];
      String at(List<String> f, int i) => i < f.length ? _dec(f[i]) : '';
      for (final line in lines.skip(1)) {
        final f = line.split('|');
        switch (f[0]) {
          case 'name':
            name = _dec(f[1]);
          case 'settings':
            overs = int.parse(f[1]);
            freeHit = f[2] == '1';
            bpo = f.length > 3 ? int.tryParse(f[3]) ?? 6 : 6;
            wide = f.length > 4 ? int.tryParse(f[4]) ?? 1 : 1;
            nb = f.length > 5 ? int.tryParse(f[5]) ?? 1 : 1;
            ppt = f.length > 6 ? int.tryParse(f[6]) ?? 11 : 11;
            lastAlone = f.length > 7 && f[7] == '1';
            wkts = f.length > 8 ? int.tryParse(f[8]) ?? 0 : 0;
            junior = f.length > 9 && f[9] == '1';
          case 'details':
            venue = at(f, 1);
            start = at(f, 2);
            end = at(f, 3);
          case 'format':
            format = f.length > 1 ? _dec(f[1]) : 'Round robin';
          case 'group':
            groups.add(f[1].split(',').where((x) => x.isNotEmpty).toList());
          case 'team':
            teams.add(TournamentTeam(f[1], _dec(f[2])));
          case 'fixture':
            fixtures.add(Fixture(
              number: int.parse(f[1]),
              teamAId: f[2],
              teamBId: f[3],
              matchId: f[4] == '-' ? null : f[4],
              stage: f.length > 5 ? f[5] : Stage.league,
              noResult: f.length > 6 && f[6] == '1',
              winnerOverride: (f.length > 7 && f[7] != '-') ? f[7] : null,
              scheduledDate: at(f, 8),
              scheduledTime: at(f, 9),
              venue: at(f, 10),
            ));
          case 'adjust':
            adj[f[1]] = TableAdjustment(int.parse(f[2]), f[3] == '-' ? null : double.parse(f[3]));
          default:
            return null;
        }
      }
      if (name == null || overs == null || teams.length < 2) return null;
      return Tournament(
        id: id, name: name, overs: overs, freeHit: freeHit, teams: teams, fixtures: fixtures, adjustments: adj,
        venue: venue, startDate: start, endDate: end, ballsPerOver: bpo, widePenaltyRuns: wide, noBallPenaltyRuns: nb,
        playersPerTeam: ppt, lastBatterCanBatAlone: lastAlone, wicketsPerInnings: wkts, juniorMatch: junior, format: format, groups: groups,
      );
    } catch (_) {
      return null;
    }
  }

  List<Tournament> list() {
    if (!dir.existsSync()) return [];
    final out = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.lcn'))
        .map((f) => load(f.uri.pathSegments.last.replaceAll('.lcn', '')))
        .whereType<Tournament>()
        .toList();
    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }

  bool delete(String id) {
    if (!_safeId(id)) return false;
    final f = _file(id);
    if (!f.existsSync()) return false;
    f.deleteSync();
    return true;
  }
}

/// Team logos (files/logos/<id>.png) and player photos (files/photos/<id>.jpg).
class ImageFiles {
  ImageFiles(this.logoDir, this.photoDir) {
    logoDir.createSync(recursive: true);
    photoDir.createSync(recursive: true);
  }
  final Directory logoDir, photoDir;
  static const maxSyncBytes = 600000;

  bool _safe(String p) => _safeId(p);

  File? fileForKey(String key) {
    if (key.startsWith('team_')) {
      final id = key.substring(5);
      return _safe(id) ? File('${logoDir.path}/$id.png') : null;
    }
    if (key.startsWith('player_')) {
      final id = key.substring(7);
      return _safe(id) ? File('${photoDir.path}/$id.jpg') : null;
    }
    return null;
  }

  File? teamLogo(String teamId) {
    final f = fileForKey('team_$teamId');
    return (f != null && f.existsSync()) ? f : null;
  }

  List<String> keys() => [
        ...logoDir.listSync().whereType<File>().where((f) => f.path.endsWith('.png')).map((f) => 'team_${f.uri.pathSegments.last.replaceAll('.png', '')}'),
        ...photoDir.listSync().whereType<File>().where((f) => f.path.endsWith('.jpg')).map((f) => 'player_${f.uri.pathSegments.last.replaceAll('.jpg', '')}'),
      ];

  int lastModified(String key) {
    final f = fileForKey(key);
    return (f != null && f.existsSync()) ? f.lastModifiedSync().millisecondsSinceEpoch : 0;
  }

  String? readBase64(String key) {
    final f = fileForKey(key);
    if (f == null || !f.existsSync() || f.lengthSync() > maxSyncBytes) return null;
    try {
      return base64Encode(f.readAsBytesSync());
    } catch (_) {
      return null;
    }
  }

  bool writeBase64(String key, String data, int modified) {
    final f = fileForKey(key);
    if (f == null) return false;
    try {
      f.writeAsBytesSync(base64Decode(data));
      if (modified > 0) f.setLastModifiedSync(DateTime.fromMillisecondsSinceEpoch(modified));
      return true;
    } catch (_) {
      return false;
    }
  }

  void delete(String key) {
    final f = fileForKey(key);
    if (f != null && f.existsSync()) f.deleteSync();
  }
}
