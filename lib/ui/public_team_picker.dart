import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/widgets.dart';
import '../domain/discover.dart';
import '../state/app_controller.dart';
import 'profile_widgets.dart';

/// Search box plus public teams. Lists the newest ones until something is typed.
class PublicTeamSearch extends StatefulWidget {
  const PublicTeamSearch({super.key, required this.onPick, this.selected = const {}, this.exclude = const {}, this.onQuery});
  final void Function(PublicTeam) onPick;
  /// Imported-team ids shown with a tick.
  final Set<String> selected;
  /// Imported-team ids to leave out.
  final Set<String> exclude;
  final ValueChanged<String>? onQuery;
  @override
  State<PublicTeamSearch> createState() => _PublicTeamSearchState();
}

class _PublicTeamSearchState extends State<PublicTeamSearch> {
  /// Teams already downloaded, so typing can filter them at once.
  static final Map<String, PublicTeam> _cache = {};
  String _query = '';
  Timer? _debounce;
  List<PublicTeam> _results = [];
  bool _loading = true;
  String? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _search(String q) async {
    final id = ++_request;
    final app = context.read<AppController>();
    var results = <PublicTeam>[];
    String? error;
    try {
      results = await app.searchPublicTeams(q.trim());
      for (final t in results) {
        _cache[t.docId] = t;
      }
    } catch (_) {
      error = 'Public teams could not be loaded. Check your connection.';
    }
    if (!mounted || id != _request) return;
    setState(() {
      _results = results;
      _error = error;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppController>();
    if (!app.publicDir.available) return const SizedBox.shrink();
    // While the server is answering, show matches from what is already here.
    final q = _query.trim().toLowerCase();
    final source = _loading && q.isNotEmpty
        ? _cache.values.where((t) => SearchText.matchesAllWords(t.name, q) || t.code.toLowerCase().contains(q))
        : _results;
    final shown = source.where((t) => !widget.exclude.contains(AppController.importedTeamId(t))).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        decoration: const InputDecoration(hintText: 'Search team name or ID', prefixIcon: Icon(Icons.search_rounded)),
        onChanged: (v) {
          widget.onQuery?.call(v);
          _debounce?.cancel();
          _request++; // drop any answer for the older text
          setState(() {
            _query = v;
            _loading = true;
            _error = null;
          });
          _debounce = Timer(const Duration(milliseconds: 200), () => _search(v));
        },
      ),
      const SizedBox(height: 10),
      Text('PUBLIC TEAMS', style: context.tt.labelSmall),
      const SizedBox(height: 8),
      if (_loading) const LinearProgressIndicator(),
      if (_loading) const SizedBox(height: 8),
      if (_error != null) Text(_error!, style: TextStyle(color: context.cs.error)),
      if (!_loading && _error == null && shown.isEmpty) Text('No public teams found.', style: context.tt.bodySmall),
      for (final t in shown)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: AppCard(
            borderColor: widget.selected.contains(AppController.importedTeamId(t)) ? context.cs.primary : null,
            onTap: () => widget.onPick(t),
            child: Row(children: [
              Avatar64(name: t.name, data: t.logoBase64, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.name, style: context.tt.titleSmall),
                  Text('${t.players.length} players · public${t.code.isEmpty ? '' : ' · ID ${t.code}'}', style: context.tt.bodySmall),
                ]),
              ),
              if (widget.selected.contains(AppController.importedTeamId(t))) Icon(Icons.check_circle_rounded, color: context.cs.primary),
            ]),
          ),
        ),
    ]);
  }
}
