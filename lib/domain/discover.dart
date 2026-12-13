import 'codec.dart';
import 'scorecard_text.dart';
import 'session.dart';
import 'match_details.dart';
import 'dart:math';

class SearchText {
  static String normalize(String t) => t.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  static List<String> words(String t) => normalize(t).split(' ').where((w) => w.isNotEmpty).toSet().toList();
  /// Firestore "starts with" trick: U+F8FF is the same character the Kotlin app uses.
  static String prefixEnd(String prefix) => '$prefix\uF8FF';
  static bool matchesAllWords(String text, String query) {
    final h = normalize(text);
    return words(query).every(h.contains);
  }
}

String publicDocId(String ownerUid, String localId) => '${ownerUid}_$localId';

class Usernames {
  static const min = 3, max = 20;
  static String normalize(String s) {
    final t = s.trim();
    return (t.startsWith('@') ? t.substring(1) : t).toLowerCase();
  }

  static String? problem(String input) {
    final n = normalize(input);
    if (n.length < min) return 'Username must be at least $min characters.';
    if (n.length > max) return 'Username can be at most $max characters.';
    if (!RegExp(r'^[a-z0-9._]+$').hasMatch(n)) return 'Use only letters, numbers, dots and underscores.';
    if (n.startsWith('.') || n.endsWith('.')) return 'Username cannot start or end with a dot.';
    return null;
  }

  static String suggest(String email) {
    var base = email.split('@').first.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_.]'), '');
    base = base.replaceAll(RegExp(r'^\.+|\.+$'), '');
    if (base.length > max - 4) base = base.substring(0, max - 4);
    if (base.isEmpty) base = 'player';
    return base + (100 + Random().nextInt(900)).toString();
  }
}

class PublicTeam {
  PublicTeam({required this.docId, required this.ownerUid, required this.name, required this.players, required this.publishedAt, this.logoBase64, this.code = '', this.playerCodes = const [], this.playerPhotos = const {}});
  final String docId, ownerUid, name, code;
  final List<String> players;
  final int publishedAt;
  final String? logoBase64;
  final List<String> playerCodes;
  /// Base64 photos keyed by player id, or by name for teams without ids.
  final Map<String, String> playerPhotos;

  String codeOfPlayer(String player) {
    final i = players.indexWhere((p) => p.trim().toLowerCase() == player.trim().toLowerCase());
    return (i >= 0 && i < playerCodes.length) ? playerCodes[i] : '';
  }

  String? photoOf(String player) {
    final c = codeOfPlayer(player);
    if (c.isNotEmpty && playerPhotos[c] != null) return playerPhotos[c];
    final n = player.trim().toLowerCase();
    return playerPhotos[player] ?? playerPhotos.entries.where((e) => e.key.toLowerCase() == n).firstOrNull?.value;
  }

  static PublicTeam? fromMap(String docId, Map<String, dynamic> d) {
    final name = d['name'], owner = d['ownerUid'];
    if (name is! String || owner is! String) return null;
    final logo = d['logoBase64'];
    return PublicTeam(
      docId: docId,
      ownerUid: owner,
      name: name,
      players: d['players'] is List ? (d['players'] as List).whereType<String>().toList() : [],
      publishedAt: (d['publishedAt'] as num?)?.toInt() ?? 0,
      logoBase64: (logo is String && logo.trim().isNotEmpty) ? logo : null,
      code: (d['code'] as String?) ?? '',
      playerCodes: d['playerCodes'] is List ? (d['playerCodes'] as List).map((e) => e is String ? e : '').toList() : [],
      playerPhotos: d['playerPhotos'] is Map
          ? {
              for (final e in (d['playerPhotos'] as Map).entries)
                if (e.key is String && e.value is String && (e.value as String).isNotEmpty) e.key as String: e.value as String,
            }
          : const {},
    );
  }
}

class PublicMatch {
  PublicMatch({
    required this.docId, required this.ownerUid, required this.teamA, required this.teamB, required this.title, required this.summary,
    required this.encodedSession, required this.live, required this.publishedAt, this.scorerId = '', this.scorerUid = '', this.scorerName = '',
    this.teamACode = '', this.teamBCode = '', this.broadcastCommand = const {},
  });
  final String docId, ownerUid, teamA, teamB, title, summary, encodedSession, scorerId, scorerUid, scorerName, teamACode, teamBCode;
  final bool live;
  final int publishedAt;
  final Map<String, dynamic> broadcastCommand;

  static const maxEncodedLength = 300000;
  static const _liveWindowMs = 6 * 60 * 60 * 1000;
  static const _maxWords = 20;

  MatchDetails get details => MatchCodec.readDetails(encodedSession);
  bool isLiveNow(int now) => live && now - publishedAt < _liveWindowMs;

  Map<String, dynamic> toMap() => {
        'ownerUid': ownerUid,
        'teamA': teamA,
        'teamB': teamB,
        'title': title,
        'titleLower': SearchText.normalize(title),
        'searchWords': [
          ...SearchText.words('$teamA $teamB').take(_maxWords - 2),
          ...[teamACode, teamBCode].where((c) => c.isNotEmpty).map((c) => c.toLowerCase()),
        ],
        'summary': summary,
        'encodedSession': encodedSession,
        'live': live,
        'publishedAt': publishedAt,
        'scorerId': scorerId,
        'broadcastCommand': broadcastCommand,
      };

  static PublicMatch? create({required String ownerUid, required String localId, required MatchSession session, required int now, String scorerId = ''}) {
    final encoded = MatchCodec.encode(session);
    if (encoded.length > maxEncodedLength) return null;
    return PublicMatch(
      docId: publicDocId(ownerUid, localId),
      ownerUid: ownerUid,
      teamA: session.setup.teamA.name,
      teamB: session.setup.teamB.name,
      title: ScorecardText.title(session),
      summary: ScorecardText.summaryLine(session),
      encodedSession: encoded,
      live: session.status != MatchStatus.complete,
      publishedAt: now,
      scorerId: scorerId,
      teamACode: session.setup.teamA.code,
      teamBCode: session.setup.teamB.code,
    );
  }

  static PublicMatch? fromMap(String docId, Map<String, dynamic> d) {
    final owner = d['ownerUid'], enc = d['encodedSession'], a = d['teamA'], b = d['teamB'];
    if (owner is! String || enc is! String || a is! String || b is! String) return null;
    return PublicMatch(
      docId: docId,
      ownerUid: owner,
      teamA: a,
      teamB: b,
      title: (d['title'] as String?) ?? '$a v $b',
      summary: (d['summary'] as String?) ?? '',
      encodedSession: enc,
      live: d['live'] == true,
      publishedAt: (d['publishedAt'] as num?)?.toInt() ?? 0,
      scorerId: (d['scorerId'] as String?) ?? '',
      scorerUid: (d['scorerUid'] as String?) ?? '',
      scorerName: (d['scorerName'] as String?) ?? '',
      broadcastCommand: d['broadcastCommand'] is Map ? Map<String, dynamic>.from((d['broadcastCommand'] as Map).map((k, v) => MapEntry('$k', v))) : const {},
    );
  }

  MatchSession? get session {
    final r = MatchCodec.decode(encodedSession);
    return r is SessionApplied ? r.session : null;
  }
}
