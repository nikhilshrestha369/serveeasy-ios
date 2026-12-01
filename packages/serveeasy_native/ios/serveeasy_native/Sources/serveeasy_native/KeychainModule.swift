import Flutter
import Security

/// Stores the access token (JWT) with Keychain Services.
///
/// - Item class: `kSecClassGenericPassword`, identified by service + account.
/// - Accessibility: `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.
///   Readable once the device has been unlocked after boot (so a background
///   refresh could still use it), and "ThisDeviceOnly" keeps it out of
///   backups, so the token never moves to another device.
/// - Keychain items survive deleting the app. The Dart session layer handles
///   that: with no saved session in the cache it deletes the stale token.
///
/// Keychain calls can block briefly, so they run off the main thread with
/// Swift concurrency, and the result is delivered back on the main thread
/// (FlutterResult must be called on the platform thread).
final class KeychainModule {
  static let channelName = "com.serveeasy/keychain"

  private let service = "com.serveeasy.auth"
  private let account = "access_token"

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let method = call.method
    let token = (call.arguments as? [String: Any])?["token"] as? String

    Task.detached(priority: .userInitiated) { [self] in
      let reply: Any?
      do {
        switch method {
        case "save":
          guard let token else {
            throw NativeError.invalidArguments("Expected { token: String }.")
          }
          try save(token)
          reply = nil
        case "read":
          reply = try read()
        case "delete":
          try delete()
          reply = nil
        default:
          reply = FlutterMethodNotImplemented
        }
      } catch let error as NativeError {
        reply = error.flutterError
      } catch {
        reply = FlutterError(
          code: "KEYCHAIN_ERROR", message: error.localizedDescription, details: nil)
      }
      await MainActor.run { result(reply) }
    }
  }

  private var baseQuery: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
    ]
  }

  /// Update in place if the item exists, otherwise add it.
  func save(_ token: String) throws {
    let data = Data(token.utf8)
    var status = SecItemUpdate(
      baseQuery as CFDictionary,
      [kSecValueData as String: data] as CFDictionary)

    if status == errSecItemNotFound {
      var item = baseQuery
      item[kSecValueData as String] = data
      item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
      status = SecItemAdd(item as CFDictionary, nil)
    }
    guard status == errSecSuccess else { throw NativeError.keychain(status) }
  }

  /// Returns nil when no token is stored.
  func read() throws -> String? {
    var query = baseQuery
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne

    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let data = item as? Data else {
      throw NativeError.keychain(status)
    }
    return String(data: data, encoding: .utf8)
  }

  /// Deleting a token that does not exist is not an error.
  func delete() throws {
    let status = SecItemDelete(baseQuery as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw NativeError.keychain(status)
    }
  }
}
