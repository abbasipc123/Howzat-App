import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../state/app_controller.dart';
import 'account_screen.dart';
import 'profile_button.dart';
import 'home_screen.dart';
import 'matches_screen.dart';
import 'discover_screen.dart';
import 'tournaments_screen.dart';
import 'teams_screen.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _i = 0;
  void go(int i) => setState(() => _i = i);

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final notice = app.takeNotice();
    if (notice != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(notice)));
      });
    }
    final pages = [HomeScreen(onNavigate: go), const MatchesScreen(), const TournamentsScreen(), const DiscoverScreen(), const TeamsScreen()];
    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: Stack(children: [
          IndexedStack(index: _i, children: pages),
          const Positioned(top: 10, right: 16, child: ProfileButton()),
        ]),
      ),
      bottomNavigationBar: ClipRect(
        child: Container(
          decoration: BoxDecoration(
            color: context.cs.surface.withOpacity(context.isDark ? 0.92 : 0.96),
            border: Border(top: BorderSide(color: context.cs.outlineVariant)),
          ),
          child: SafeArea(
            top: false,
            child: NavigationBar(
              selectedIndex: _i,
              onDestinationSelected: go,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              destinations: const [
                NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
                NavigationDestination(icon: Icon(Icons.sports_cricket_outlined), selectedIcon: Icon(Icons.sports_cricket), label: 'Matches'),
                NavigationDestination(icon: Icon(Icons.emoji_events_outlined), selectedIcon: Icon(Icons.emoji_events_rounded), label: 'Cups'),
                NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore_rounded), label: 'Discover'),
                NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups_rounded), label: 'Teams'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
