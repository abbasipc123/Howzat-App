import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app.dart';
import 'core/theme/app_theme.dart';
import 'firebase_options.dart';
import 'state/app_controller.dart';
import 'sync/auth_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent));
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  // Same Firebase project as the Kotlin app. If it cannot start, the app still works offline.
  var firebaseReady = false;
  try {
    await Firebase.initializeApp(options: kFirebaseOptions);
    firebaseReady = true;
  } catch (e) {
    debugPrint('Firebase not available: $e');
  }

  final prefs = await SharedPreferences.getInstance();
  final theme = ThemeController(prefs);
  final auth = AuthRepository(available: firebaseReady);
  final controller = await AppController.create(auth: auth, firebaseReady: firebaseReady, prefs: prefs);

  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: theme),
      ChangeNotifierProvider.value(value: controller),
    ],
    child: const HowzatApp(),
  ));
}
