import CoreLocation
import Flutter

/// Core Location for Flutter.
///
/// - MethodChannel `getCurrentLocation`: asks for when-in-use permission if
///   needed, then returns one fix `{lat, lng, accuracy, timestamp}`.
/// - EventChannel: streams fixes while Dart listens. `onCancel` (the map
///   screen closed) stops updates immediately, which saves battery.
/// - Denied / restricted permission comes back as PERMISSION_DENIED /
///   PERMISSION_RESTRICTED; other failures as LOCATION_UNAVAILABLE.
///
/// Threading: the manager is created on the main thread, so Core Location
/// calls the delegate on the main thread. All state here is touched only on
/// the main thread, and async work runs in `Task { @MainActor ... }`.
final class LocationModule: NSObject, CLLocationManagerDelegate, FlutterStreamHandler {
  static let methodChannelName = "com.serveeasy/location"
  static let eventChannelName = "com.serveeasy/location/updates"

  private let manager = CLLocationManager()
  private var authorizationWaiters: [CheckedContinuation<CLAuthorizationStatus, Never>] = []
  private var locationWaiters: [CheckedContinuation<CLLocation, Error>] = []
  private var eventSink: FlutterEventSink?

  override init() {
    super.init()
    manager.delegate = self
    // ~100 m is plenty to sort providers by distance, and uses Wi-Fi/cell
    // positioning instead of keeping GPS at full power.
    manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    manager.distanceFilter = 50
  }

  // MARK: MethodChannel

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getCurrentLocation":
      Task { @MainActor in
        do {
          let location = try await self.currentLocation()
          result(Self.encode(location))
        } catch let error as NativeError {
          result(error.flutterError)
        } catch {
          result(NativeError.locationUnavailable(error.localizedDescription).flutterError)
        }
      }
    case "getPermissionStatus":
      result(Self.name(of: authorizationStatus))
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func currentLocation() async throws -> CLLocation {
    try await ensureAuthorized()
    // Reuse a fix from the last minute instead of powering up the radios.
    if let recent = manager.location, abs(recent.timestamp.timeIntervalSinceNow) < 60 {
      return recent
    }
    return try await withCheckedThrowingContinuation { continuation in
      locationWaiters.append(continuation)
      if locationWaiters.count == 1 { manager.requestLocation() }
    }
  }

  private func ensureAuthorized() async throws {
    var status = authorizationStatus
    if status == .notDetermined {
      status = await withCheckedContinuation { continuation in
        authorizationWaiters.append(continuation)
        manager.requestWhenInUseAuthorization()
      }
    }
    if let error = Self.permissionError(for: status) { throw error }
  }

  // MARK: EventChannel

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    eventSink = events
    Task { @MainActor in
      do {
        try await self.ensureAuthorized()
        if self.eventSink != nil { self.manager.startUpdatingLocation() }
      } catch let error as NativeError {
        events(error.flutterError)
      } catch {
        events(NativeError.locationUnavailable(error.localizedDescription).flutterError)
      }
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    manager.stopUpdatingLocation()
    return nil
  }

  // MARK: CLLocationManagerDelegate

  /// iOS 14+.
  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    authorizationChanged()
  }

  /// iOS 13.
  func locationManager(
    _ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus
  ) {
    authorizationChanged()
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let location = locations.last else { return }
    let waiters = locationWaiters
    locationWaiters.removeAll()
    waiters.forEach { $0.resume(returning: location) }
    eventSink?(Self.encode(location))
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    let code = (error as? CLError)?.code
    // "Location unknown" is temporary while streaming; Core Location retries.
    if code == .locationUnknown && locationWaiters.isEmpty { return }

    let nativeError: NativeError =
      code == .denied
      ? .permissionDenied("Location permission is off. You can turn it on in Settings.")
      : .locationUnavailable(error.localizedDescription)
    let waiters = locationWaiters
    locationWaiters.removeAll()
    waiters.forEach { $0.resume(throwing: nativeError) }
    eventSink?(nativeError.flutterError)
  }

  private func authorizationChanged() {
    let status = authorizationStatus
    guard status != .notDetermined else { return }

    let waiters = authorizationWaiters
    authorizationWaiters.removeAll()
    waiters.forEach { $0.resume(returning: status) }

    // The user changed the permission in Settings while the map was open.
    guard let sink = eventSink else { return }
    if let error = Self.permissionError(for: status) {
      manager.stopUpdatingLocation()
      sink(error.flutterError)
    } else {
      manager.startUpdatingLocation()
    }
  }

  // MARK: Helpers

  private var authorizationStatus: CLAuthorizationStatus {
    if #available(iOS 14.0, *) {
      return manager.authorizationStatus
    }
    return CLLocationManager.authorizationStatus()
  }

  private static func permissionError(for status: CLAuthorizationStatus) -> NativeError? {
    switch status {
    case .authorizedWhenInUse, .authorizedAlways, .notDetermined:
      return nil
    case .restricted:
      return .permissionRestricted(
        "Location is restricted on this device, for example by Screen Time.")
    case .denied:
      return .permissionDenied("Location permission is off. You can turn it on in Settings.")
    @unknown default:
      return .permissionDenied("Location permission is not available.")
    }
  }

  private static func name(of status: CLAuthorizationStatus) -> String {
    switch status {
    case .notDetermined: return "notDetermined"
    case .restricted: return "restricted"
    case .denied: return "denied"
    case .authorizedAlways: return "authorizedAlways"
    case .authorizedWhenInUse: return "authorizedWhenInUse"
    @unknown default: return "unknown"
    }
  }

  private static func encode(_ location: CLLocation) -> [String: Any] {
    [
      "lat": location.coordinate.latitude,
      "lng": location.coordinate.longitude,
      "accuracy": location.horizontalAccuracy,
      "timestamp": location.timestamp.timeIntervalSince1970 * 1000,
    ]
  }
}
