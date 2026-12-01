import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../core/native/token_store.dart';
import '../../core/network/api_client.dart';
import '../local/cache_store.dart';
import '../models/user.dart';
import '../remote/auth_api.dart';

/// Owns the session: where the token lives and what "signed in" means.
///
/// - Token: Keychain ([TokenStore]) for persistence + [TokenHolder] in memory
///   for the auth interceptor.
/// - User and expiry: the Hive session box, so the profile can be shown
///   offline and an expired session is detected at startup without a request.
class AuthRepository {
  AuthRepository({
    required AuthApi api,
    required TokenStore tokenStore,
    required TokenHolder tokens,
    required CacheStore cache,
    DateTime Function()? clock,
  }) : _api = api,
       _tokenStore = tokenStore,
       _tokens = tokens,
       _cache = cache,
       _now = clock ?? DateTime.now;

  static const _log = AppLogger('AuthRepository');

  final AuthApi _api;
  final TokenStore _tokenStore;
  final TokenHolder _tokens;
  final CacheStore _cache;
  final DateTime Function() _now;

  String? get accessToken => _tokens.token;

  Future<User> login({required String email, required String password}) async {
    final session = await _api.login(email: email.trim(), password: password);
    await _persist(session);
    return session.user;
  }

  Future<User> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final session = await _api.register(
      name: name.trim(),
      email: email.trim(),
      password: password,
    );
    await _persist(session);
    return session.user;
  }

  /// Called on app start. Returns the user if a valid session is stored.
  Future<User?> restoreSession() async {
    final saved = _cache.readSession();
    String? token;
    try {
      token = await _tokenStore.read();
    } on NativeException catch (e) {
      _log.warning('could not read token (${e.code})');
    }
    if (saved == null || token == null || !_now().isBefore(saved.expiresAt)) {
      await _clearLocalState();
      return null;
    }
    _tokens.token = token;
    return saved.user;
  }

  /// Clears the Keychain entry, the cache and the in-memory token.
  Future<void> logout() => _clearLocalState();

  Future<void> registerPushToken(String pushToken) =>
      _api.registerDevice(pushToken);

  Future<void> _persist(AuthSession session) async {
    await _tokenStore.write(session.accessToken);
    await _cache.saveSession(session.user, session.expiresAt);
    _tokens.token = session.accessToken;
  }

  Future<void> _clearLocalState() async {
    _tokens.token = null;
    try {
      await _tokenStore.delete();
    } on NativeException catch (e) {
      _log.warning('could not delete token (${e.code})');
    }
    await _cache.clear();
  }
}
