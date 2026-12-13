import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/theme/app_theme.dart';
import 'core/ui/widgets.dart';
import 'ui/shell.dart';

class HowzatApp extends StatelessWidget {
  const HowzatApp({super.key});
  @override
  Widget build(BuildContext context) {
    final t = context.watch<ThemeController>();
    return MaterialApp(
      title: 'Howzat',
      debugShowCheckedModeBanner: false,
      themeMode: t.mode,
      theme: buildTheme(t.palette, Brightness.light),
      darkTheme: buildTheme(t.palette, Brightness.dark),
      builder: (context, child) => AppBackground(child: child ?? const SizedBox.shrink()),
      home: const Shell(),
    );
  }
}
