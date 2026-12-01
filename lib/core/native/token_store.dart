/// Durable storage for the access token.
///
/// On iOS this is backed by the Keychain through a native Swift module (added
/// with the native milestone). The token is never written to
/// SharedPreferences or the Hive cache.
abstract interface class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> delete();
}

/// Used in tests and on platforms without the native module. Nothing
/// survives an app restart.
class InMemoryTokenStore implements TokenStore {
  String? _token;

  @override
  Future<String?> read() async => _token;

  @override
  Future<void> write(String token) async => _token = token;

  @override
  Future<void> delete() async => _token = null;
}
