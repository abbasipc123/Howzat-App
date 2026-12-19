import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../state/app_controller.dart';
import 'account_screen.dart';
import 'dock.dart';
import 'profile_button.dart';
import 'home_screen.dart';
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
  bool _compact = false;
  void go(int i) => setState(() {
        _i = i;
        _compact = false;
      });

  // Scroll down: shrink the dock. Scroll up (or reach the top): expand it.
  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    var next = _compact;
    if (n.metrics.pixels <= n.metrics.minScrollExtent) {
      next = false;
    } else if (n is UserScrollNotification) {
      if (n.direction == ScrollDirection.reverse && n.metrics.maxScrollExtent > 0) next = true;
      if (n.direction == ScrollDirection.forward) next = false;
    }
    if (next != _compact) setState(() => _compact = next);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final notice = app.takeNotice();
    if (notice != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(notice)));
      });
    }
    final pages = [HomeScreen(onNavigate: go), const TournamentsScreen(), const DiscoverScreen(), const TeamsScreen()];
    return Scaffold(
      extendBody: true,
      body: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: SafeArea(
          bottom: false,
          child: Stack(children: [
            IndexedStack(index: _i, children: pages),
            // Home carries its own profile button in its header so it scrolls away with the page.
            if (_i != 0) const Positioned(top: 10, right: 16, child: ProfileButton()),
          ]),
        ),
      ),
      bottomNavigationBar: GlassDock(
        index: _i,
        compact: _compact,
        onTap: go,
        items: const [
          DockItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
          DockItem(Icons.emoji_events_outlined, Icons.emoji_events_rounded, 'Cups'),
          DockItem(Icons.explore_outlined, Icons.explore_rounded, 'Discover'),
          DockItem(Icons.groups_outlined, Icons.groups_rounded, 'Teams'),
        ],
      ),
    );
  }
}
