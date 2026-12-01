import Flutter
import Security

/// Every error a native module can return to Dart.
///
/// Each case becomes a `FlutterError` with a stable `code`, which the Dart
/// side turns into `NativeException(code, message)`. Dart never sees a raw
/// Swift or Objective-C exception.
enum NativeError: Error {
  case permissionDenied(String)
  case permissionRestricted(String)
  case locationUnavailable(String)
  case keychain(OSStatus)
  case invalidArguments(String)

  var flutterError: FlutterError {
    switch self {
    case .permissionDenied(let message):
      return FlutterError(code: "PERMISSION_DENIED", message: message, details: nil)
    case .permissionRestricted(let message):
      return FlutterError(code: "PERMISSION_RESTRICTED", message: message, details: nil)
    case .locationUnavailable(let message):
      return FlutterError(code: "LOCATION_UNAVAILABLE", message: message, details: nil)
    case .keychain(let status):
      let text = (SecCopyErrorMessageString(status, nil) as String?) ?? "OSStatus \(status)"
      return FlutterError(code: "KEYCHAIN_ERROR", message: text, details: Int(status))
    case .invalidArguments(let message):
      return FlutterError(code: "INVALID_ARGUMENTS", message: message, details: nil)
    }
  }
}
