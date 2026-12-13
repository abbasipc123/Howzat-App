import 'package:intl/intl.dart';

enum MatchType {
  normal('Normal'),
  tournament('Tournament');

  const MatchType(this.label);
  final String label;
  String get wire => name.toUpperCase();
}

class MatchDetails {
  const MatchDetails({this.startMillis, this.venue = '', this.type = MatchType.normal, this.tournamentName = ''});
  final int? startMillis;
  final String venue;
  final MatchType type;
  final String tournamentName;

  static const maxText = 80;
  bool get isEmpty => startMillis == null && venue.trim().isEmpty && type == MatchType.normal && tournamentName.trim().isEmpty;

  MatchDetails cleaned() {
    String cut(String s) => s.trim().length > maxText ? s.trim().substring(0, maxText) : s.trim();
    return MatchDetails(
      startMillis: startMillis,
      venue: cut(venue),
      type: type,
      tournamentName: type == MatchType.tournament ? cut(tournamentName) : '',
    );
  }

  String? get summary {
    final parts = <String>[];
    if (startMillis != null) {
      final d = DateTime.fromMillisecondsSinceEpoch(startMillis!);
      parts.add('${DateFormat('EEE, d MMM yyyy').format(d)} · ${DateFormat('h:mm a').format(d)}');
    }
    if (venue.trim().isNotEmpty) parts.add(venue.trim());
    if (type == MatchType.tournament) parts.add(tournamentName.isEmpty ? 'Tournament' : 'Tournament: $tournamentName');
    return parts.isEmpty ? null : parts.join(' · ');
  }
}
