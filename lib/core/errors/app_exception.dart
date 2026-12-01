/// All errors the UI can see. Lower layers (Dio, platform channels, Hive)
/// translate their own exceptions into one of these, so screens only ever
/// `switch` over this sealed type.
sealed class AppException implements Exception {
  const AppException(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// No connection, DNS failure or timeout.
class NetworkException extends AppException {
  const NetworkException([super.message = 'No internet connection.']);
}

/// The device is known to be offline, so the action was not attempted.
class OfflineException extends AppException {
  const OfflineException([
    super.message = 'You are offline. This action needs a connection.',
  ]);
}

/// HTTP 401: the token is missing, expired or invalid.
class UnauthorizedException extends AppException {
  const UnauthorizedException([
    super.message = 'Your session has expired. Please sign in again.',
  ]);
}

/// HTTP 400 with optional per-field messages.
class ValidationException extends AppException {
  const ValidationException(super.message, {this.fieldErrors = const {}});

  final Map<String, String> fieldErrors;
}

/// HTTP 404.
class NotFoundException extends AppException {
  const NotFoundException([super.message = 'Not found.']);
}

/// HTTP 409, for example a slot that another user booked first.
class ConflictException extends AppException {
  const ConflictException(super.message, {this.code});

  final String? code;
}

/// HTTP 5xx.
class ServerException extends AppException {
  const ServerException([
    super.message = 'Something went wrong on our side. Please try again.',
  ]);
}

/// Typed error coming back from a native Swift module through a channel.
class NativeException extends AppException {
  const NativeException(this.code, super.message);

  /// For example PERMISSION_DENIED, LOCATION_UNAVAILABLE, KEYCHAIN_ERROR.
  final String code;
}

class UnknownException extends AppException {
  const UnknownException([super.message = 'Unexpected error.']);
}
