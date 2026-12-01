import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/models/user.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/booking_repository.dart';

enum SessionStatus { unknown, authenticated, unauthenticated }

/// App-wide session state. The router listens to it: `unknown` shows the
/// splash, `unauthenticated` the login screen, `authenticated` the app.
///
/// [login] and [register] throw `AppException` so the form can show field
/// errors; the form keeps its own "submitting" flag.
class SessionController extends ChangeNotifier {
  SessionController({
    required AuthRepository auth,
    required BookingRepository bookings,
  }) : _auth = auth,
       _bookings = bookings;

  final AuthRepository _auth;
  final BookingRepository _bookings;

  SessionStatus _status = SessionStatus.unknown;
  User? _user;
  bool _expired = false;
  bool _signingOut = false;

  SessionStatus get status => _status;
  User? get user => _user;

  /// True right after a 401 logged the user out; the login screen shows a
  /// "session expired" message once.
  bool get sessionExpired => _expired;

  Future<void> restore() async {
    _setUser(await _auth.restoreSession());
  }

  Future<void> login({required String email, required String password}) async {
    _setUser(await _auth.login(email: email, password: password));
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    _setUser(
      await _auth.register(name: name, email: email, password: password),
    );
  }

  Future<void> logout() => _signOut(expired: false);

  /// Called by the auth interceptor on a 401. Several requests can fail at
  /// once, so this is guarded to sign out only once.
  void onSessionExpired() {
    if (_status != SessionStatus.authenticated) return;
    unawaited(_signOut(expired: true));
  }

  void clearExpiredFlag() => _expired = false;

  Future<void> _signOut({required bool expired}) async {
    if (_signingOut) return;
    _signingOut = true;
    try {
      _bookings.stopLiveUpdates();
      await _auth.logout();
      _expired = expired;
      _setUser(null);
    } finally {
      _signingOut = false;
    }
  }

  void _setUser(User? user) {
    _user = user;
    _status = user == null
        ? SessionStatus.unauthenticated
        : SessionStatus.authenticated;
    final token = _auth.accessToken;
    if (user != null && token != null) {
      _expired = false;
      _bookings.startLiveUpdates(token);
    }
    notifyListeners();
  }
}
