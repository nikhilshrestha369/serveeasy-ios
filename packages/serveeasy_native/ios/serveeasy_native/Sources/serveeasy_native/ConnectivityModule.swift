import Flutter
import Network

/// Network reachability for Flutter, using `NWPathMonitor`.
///
/// EventChannel `com.serveeasy/connectivity` sends `true` (online) or
/// `false` (offline). The monitor reports the current path as soon as it
/// starts, so Dart gets the initial state immediately, and then every change.
///
/// The monitor runs only while Dart listens: `onCancel` stops it.
final class ConnectivityModule: NSObject, FlutterStreamHandler {
  static let eventChannelName = "com.serveeasy/connectivity"

  private var monitor: NWPathMonitor?
  private let queue = DispatchQueue(label: "com.serveeasy.connectivity")

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    monitor?.cancel()
    let monitor = NWPathMonitor()
    // The handler is @Sendable (runs on `queue`), so it keeps no mutable
    // state; Dart ignores repeated values.
    monitor.pathUpdateHandler = { path in
      // "satisfied" = a usable route exists. It does not prove the server is
      // reachable; the Dart repositories also fall back to the cache when a
      // request fails with a network error.
      let online = path.status == .satisfied
      // EventSink must be called on the main thread.
      DispatchQueue.main.async { events(online) }
    }
    monitor.start(queue: queue)
    self.monitor = monitor
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    monitor?.cancel()
    monitor = nil
    return nil
  }
}
