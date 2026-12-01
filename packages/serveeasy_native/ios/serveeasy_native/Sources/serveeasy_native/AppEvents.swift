import Flutter
import UIKit
import UserNotifications

/// Push notifications for Flutter.
///
/// MethodChannel `com.serveeasy/push`:
///   `requestPermission` -> "granted" | "denied" (and registers with APNs)
///   `getPermissionStatus` -> "notDetermined" | "denied" | "authorized" | ...
///
/// EventChannel `com.serveeasy/app-events` sends maps with a `type`:
///   token       {token}            APNs device token (hex)
///   tokenError  {message}          registration failed (normal on Simulator)
///   message     {payload, title, body}  arrived while the app was in front
///   tap         {payload}          the user tapped a notification
///
/// Events that happen before Dart starts listening (for example the tap that
/// launched a closed app) are buffered and delivered on `onListen`.
final class AppEvents: NSObject, FlutterStreamHandler, UNUserNotificationCenterDelegate {
  static let shared = AppEvents()
  static let methodChannelName = "com.serveeasy/push"
  static let eventChannelName = "com.serveeasy/app-events"

  private var sink: FlutterEventSink?
  private var pending: [[String: Any]] = []

  /// Becomes the notification-center delegate. Called while the plugin is
  /// registered, which happens as the app's first scene connects.
  func install() {
    UNUserNotificationCenter.current().delegate = self
  }

  private func send(_ event: [String: Any]) {
    DispatchQueue.main.async {
      if let sink = self.sink {
        sink(event)
      } else {
        self.pending.append(event)
      }
    }
  }

  // MARK: FlutterStreamHandler

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    sink = events
    let queued = pending
    pending.removeAll()
    queued.forEach { events($0) }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  // MARK: MethodChannel

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "requestPermission":
      Task { @MainActor in
        do {
          let granted = try await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])
          if granted { UIApplication.shared.registerForRemoteNotifications() }
          result(granted ? "granted" : "denied")
        } catch {
          result(FlutterError(code: "PUSH_ERROR", message: error.localizedDescription, details: nil))
        }
      }
    case "getPermissionStatus":
      Task { @MainActor in
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        let status = Self.name(of: settings.authorizationStatus)
        // Tokens can change; re-register on every launch once allowed.
        if status == "authorized" || status == "provisional" {
          UIApplication.shared.registerForRemoteNotifications()
        }
        result(status)
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: APNs registration (forwarded by the plugin's app delegate hooks)

  func didRegister(deviceToken: Data) {
    let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
    send(["type": "token", "token": hex])
  }

  func didFailToRegister(_ error: Error) {
    send(["type": "tokenError", "message": error.localizedDescription])
  }

  // MARK: UNUserNotificationCenterDelegate

  /// App in the foreground: tell Dart (so lists can refresh) and still show
  /// the banner.
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    let content = notification.request.content
    send([
      "type": "message",
      "payload": Self.json(content.userInfo),
      "title": content.title,
      "body": content.body,
    ])
    if #available(iOS 14.0, *) {
      completionHandler([.banner, .list, .sound])
    } else {
      completionHandler([.alert, .sound])
    }
  }

  /// The user tapped a notification (app in background or launched by it).
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    send(["type": "tap", "payload": Self.json(response.notification.request.content.userInfo)])
    completionHandler()
  }

  // MARK: Helpers

  /// userInfo can hold types the channel codec cannot send, so it crosses
  /// as a JSON string.
  private static func json(_ userInfo: [AnyHashable: Any]) -> String {
    var clean: [String: Any] = [:]
    for (key, value) in userInfo {
      if let key = key as? String { clean[key] = value }
    }
    guard JSONSerialization.isValidJSONObject(clean),
      let data = try? JSONSerialization.data(withJSONObject: clean)
    else { return "{}" }
    return String(data: data, encoding: .utf8) ?? "{}"
  }

  private static func name(of status: UNAuthorizationStatus) -> String {
    switch status {
    case .notDetermined: return "notDetermined"
    case .denied: return "denied"
    case .authorized: return "authorized"
    case .provisional: return "provisional"
    // .ephemeral (App Clips, iOS 14+) falls through to here.
    @unknown default: return "unknown"
    }
  }
}
