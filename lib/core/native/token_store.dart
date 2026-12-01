import 'package:flutter/services.dart';
import 'package:serveeasy_native/serveeasy_native.dart';

import 'native_call.dart';

/// Durable storage for the access token.
///
/// On iOS it is the Keychain, through the native Swift module. The token is
/// never written to SharedPreferences or the Hive cache.
abstract interface class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> delete();
}

/// Keychain Services via MethodChannel `com.serveeasy/keychain`.
/// Failures arrive as `NativeException('KEYCHAIN_ERROR', ...)`.
class KeychainTokenStore implements TokenStore {
  KeychainTokenStore({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(NativeChannels.keychain);

  final MethodChannel _channel;

  @override
  Future<String?> read() =>
      guardNative(() => _channel.invokeMethod<String>('read'));

  @override
  Future<void> write(String token) =>
      guardNative(() => _channel.invokeMethod<void>('save', {'token': token}));

  @override
  Future<void> delete() =>
      guardNative(() => _channel.invokeMethod<void>('delete'));
}

/// Used in tests and on platforms without the native module (the Android
/// preview). Nothing survives an app restart.
class InMemoryTokenStore implements TokenStore {
  String? _token;

  @override
  Future<String?> read() async => _token;

  @override
  Future<void> write(String token) async => _token = token;

  @override
  Future<void> delete() async => _token = null;
}
