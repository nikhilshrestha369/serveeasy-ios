import 'package:flutter/services.dart';

import '../errors/app_exception.dart';

/// Runs a platform-channel call and turns failures into [NativeException]:
/// - `PlatformException` -> its code (PERMISSION_DENIED, KEYCHAIN_ERROR, ...)
/// - `MissingPluginException` -> UNAVAILABLE (no native side, e.g. Android)
Future<T> guardNative<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on PlatformException catch (e) {
    throw nativeExceptionFrom(e);
  } on MissingPluginException {
    throw const NativeException(
      'UNAVAILABLE',
      'This feature is not available on this device.',
    );
  }
}

NativeException nativeExceptionFrom(Object error) => switch (error) {
  PlatformException(:final code, :final message) => NativeException(
    code,
    message ?? 'Native error ($code).',
  ),
  NativeException() => error,
  _ => NativeException('UNKNOWN', error.toString()),
};
