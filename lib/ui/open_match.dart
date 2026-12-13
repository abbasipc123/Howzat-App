import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../data/stores.dart';
import '../domain/session.dart';
import '../state/app_controller.dart';
import 'scorecard_screen.dart';
import 'scoring_screen.dart';

/// Live matches open in the scorer, finished ones in the scorecard.
void openMatch(BuildContext context, SavedMatch m) {
  final app = context.read<AppController>();
  app.openMatch(m);
  final live = m.session.status != MatchStatus.complete;
  Navigator.push(context, MaterialPageRoute(builder: (_) => live ? const ScoringScreen() : const ScorecardScreen()))
      .then((_) => app.closeMatch());
}
