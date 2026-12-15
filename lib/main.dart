import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app.dart';
import 'broadcast/broadcast_hub.dart';
import 'core/theme/app_theme.dart';
import 'firebase_options.dart';
import 'state/app_controller.dart';
import 'sync/auth_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
  ));
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const _HowzatBootstrap());
}

/// Shows a branded first frame immediately instead of leaving Android's black
/// launch surface visible while Firebase and the local stores initialize.
class _HowzatBootstrap extends StatefulWidget {
  const _HowzatBootstrap();
  @override
  State<_HowzatBootstrap> createState() => _HowzatBootstrapState();
}

class _HowzatBootstrapState extends State<_HowzatBootstrap> {
  ThemeController? _theme;
  AppController? _controller;
  BroadcastHub? _hub;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      // The branded first frame stays visible while Firebase initializes;
      // local scoring remains available if Firebase itself is unavailable.
      var firebaseReady = false;
      try {
        await Firebase.initializeApp(options: kFirebaseOptions);
        firebaseReady = true;
      } catch (e) {
        debugPrint('Firebase not available during startup: $e');
      }

      final prefs = await SharedPreferences.getInstance();
      final theme = ThemeController(prefs);
      final auth = AuthRepository(available: firebaseReady);
      final controller = await AppController.create(auth: auth, firebaseReady: firebaseReady, prefs: prefs);
      if (!mounted) return;
      setState(() {
        _theme = theme;
        _controller = controller;
        _hub = BroadcastHub(controller);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = _theme;
    final controller = _controller;
    final hub = _hub;
    if (theme != null && controller != null && hub != null) {
      return MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: controller),
          ChangeNotifierProvider.value(value: hub),
        ],
        child: const HowzatApp(),
      );
    }
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF101216),
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(color: const Color(0xFF26313A), borderRadius: BorderRadius.circular(22)),
              child: const Icon(Icons.sports_cricket_rounded, color: Color(0xFF8DB7D8), size: 36),
            ),
            const SizedBox(height: 18),
            const Text('HOWZAT', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 2.2)),
            const SizedBox(height: 20),
            if (_error == null)
              const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF8DB7D8)))
            else ...[
              const Text('Could not start the app.', style: TextStyle(color: Colors.white70)),
              TextButton(onPressed: () { setState(() => _error = null); _initialize(); }, child: const Text('Retry')),
            ],
          ]),
        ),
      ),
    );
  }
}
