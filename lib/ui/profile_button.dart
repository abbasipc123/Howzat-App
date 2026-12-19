import 'dart:io' show File;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../state/app_controller.dart';
import 'account_screen.dart';

/// Round avatar at the top right of every tab: your photo, or your initials. Opens Account & settings.
class ProfileButton extends StatelessWidget {
  const ProfileButton({super.key, this.size = 42});

  /// Same size as the search button next to it on Home.
  final double size;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppController>();
    final photo = app.profilePhoto;
    final name = app.profileName.isNotEmpty ? app.profileName : (app.auth.currentUser?.displayName ?? app.auth.currentUser?.email ?? '');
    final parts = name.trim().split(RegExp(r'[\s._@]+')).where((w) => w.isNotEmpty).toList();
    final initials = parts.isEmpty ? '' : parts.take(2).map((w) => w[0]).join().toUpperCase();
    final cs = context.cs;

    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountScreen())),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: cs.primary,
          border: Border.all(color: cs.surface, width: 2),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.25), blurRadius: 8, offset: const Offset(0, 2))],
          image: photo != null ? DecorationImage(image: FileImage(File(photo.path)), fit: BoxFit.cover) : null,
        ),
        alignment: Alignment.center,
        child: photo != null
            ? null
            : (initials.isEmpty
                ? Icon(Icons.person_rounded, color: cs.onPrimary, size: size * 0.55)
                : Text(initials, style: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.w800, fontSize: size * 0.37))),
      ),
    );
  }
}
