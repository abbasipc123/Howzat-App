import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../firebase_options.dart';

class AccountUser {
  const AccountUser({required this.uid, required this.email, this.displayName, this.isNewUser = false});
  final String uid;
  final String email;
  final String? displayName;
  final bool isNewUser;
  AccountUser copyWith({bool? isNewUser}) => AccountUser(uid: uid, email: email, displayName: displayName, isNewUser: isNewUser ?? this.isNewUser);
}

/// Same Firebase Auth project as the Kotlin app: email/password + Google.
class AuthRepository extends ChangeNotifier {
  AuthRepository({required this.available}) {
    if (available) {
      _auth = FirebaseAuth.instance;
      _user = _map(_auth!.currentUser);
      _auth!.authStateChanges().listen((u) {
        _user = _map(u);
        notifyListeners();
      });
    }
  }

  final bool available;
  FirebaseAuth? _auth;
  AccountUser? _user;
  AccountUser? get currentUser => _user;

  static const _unavailable = 'Firebase is not available. Check google-services.json / firebase_options.dart.';

  AccountUser? _map(User? u) => u == null
      ? null
      : AccountUser(uid: u.uid, email: u.email ?? 'No Email', displayName: u.displayName ?? u.email?.split('@').first);

  Future<AccountUser> signUp(String email, String password) async {
    if (_auth == null) throw StateError(_unavailable);
    final r = await _auth!.createUserWithEmailAndPassword(email: email, password: password);
    _user = _map(r.user);
    notifyListeners();
    return _user!;
  }

  Future<AccountUser> signIn(String email, String password) async {
    if (_auth == null) throw StateError(_unavailable);
    final r = await _auth!.signInWithEmailAndPassword(email: email, password: password);
    _user = _map(r.user);
    notifyListeners();
    return _user!;
  }

  Future<AccountUser> signInWithGoogle() async {
    if (_auth == null) throw StateError(_unavailable);
    final g = GoogleSignIn(scopes: const ['email'], serverClientId: kGoogleWebClientId.isEmpty ? null : kGoogleWebClientId);
    final acct = await g.signIn();
    if (acct == null) throw StateError('Google sign-in was cancelled.');
    final tokens = await acct.authentication;
    if (tokens.idToken == null) throw StateError('Google did not return an ID token.');
    final cred = GoogleAuthProvider.credential(idToken: tokens.idToken);
    final r = await _auth!.signInWithCredential(cred);
    _user = _map(r.user)?.copyWith(isNewUser: r.additionalUserInfo?.isNewUser == true);
    notifyListeners();
    return _user!;
  }

  Future<void> signOut() async {
    try {
      await GoogleSignIn().signOut();
    } catch (_) {}
    await _auth?.signOut();
    _user = null;
    notifyListeners();
  }

  Future<void> sendPasswordReset(String email) async {
    if (_auth == null) throw StateError(_unavailable);
    await _auth!.sendPasswordResetEmail(email: email);
  }

  Future<void> deleteAccount() async {
    final u = _auth?.currentUser;
    if (u == null) throw StateError('No user logged in.');
    await u.delete();
    _user = null;
    notifyListeners();
  }
}
