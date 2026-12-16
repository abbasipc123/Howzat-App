import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _offline = 'No internet connection. Please check your network and try again.';

/// Turns a technical error into a sentence anyone can understand.
String friendlyError(Object e) {
  debugPrint('Error: $e');
  final code = switch (e) {
    FirebaseException(:final code) => code,
    PlatformException(:final code) => code,
    _ => '',
  };
  final raw = e.toString();
  final text = raw.toLowerCase();

  if (code == 'network-request-failed' ||
      code == 'network_error' ||
      code == 'unavailable' ||
      code == 'deadline-exceeded' ||
      text.contains('network') ||
      text.contains('socketexception') ||
      text.contains('failed host lookup') ||
      text.contains('apiexception: 7')) {
    return _offline;
  }

  switch (code) {
    case 'invalid-email':
      return 'That email address does not look right.';
    case 'invalid-credential':
    case 'wrong-password':
    case 'user-not-found':
      return 'Wrong email or password.';
    case 'email-already-in-use':
      return 'An account with this email already exists. Try signing in.';
    case 'weak-password':
      return 'Choose a password with at least 6 characters.';
    case 'missing-password':
    case 'missing-email':
    case 'channel-error':
      return 'Please enter your email and password.';
    case 'user-disabled':
      return 'This account has been disabled.';
    case 'too-many-requests':
      return 'Too many attempts. Please wait a few minutes and try again.';
    case 'requires-recent-login':
      return 'Please sign out, sign in again, then retry.';
    case 'account-exists-with-different-credential':
      return 'This email uses a different sign-in method.';
    case 'sign_in_canceled':
      return 'Google sign-in was cancelled.';
    case 'sign_in_failed':
      // 10 means this build's signing key is not registered in Firebase.
      return text.contains('apiexception: 10')
          ? 'Google sign-in is not set up for this version of the app (error 10).'
          : 'Google sign-in did not work. Please try again.';
    case 'permission-denied':
      return 'You do not have permission to do that.';
  }

  // Messages the app itself wrote are already readable.
  if (e is StateError) return e.message;
  if (e is ArgumentError) return '${e.message}';
  return 'Something went wrong. Please try again.';
}
