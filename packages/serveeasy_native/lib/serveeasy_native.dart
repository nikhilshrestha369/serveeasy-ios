/// Channel names shared by the Dart wrappers (in the app) and the Swift
/// modules (in `ios/serveeasy_native/Sources`). Keeping them in one Dart
/// file means a rename only has to happen here and in one Swift constant.
library;

abstract final class NativeChannels {
  /// MethodChannel: `save {token}`, `read`, `delete`.
  static const keychain = 'com.serveeasy/keychain';

  /// MethodChannel: `getCurrentLocation`, `getPermissionStatus`.
  static const location = 'com.serveeasy/location';

  /// EventChannel: `{lat, lng, accuracy, timestamp}` while listened to.
  static const locationUpdates = 'com.serveeasy/location/updates';

  /// EventChannel: `true` (online) / `false` (offline) from NWPathMonitor.
  static const connectivity = 'com.serveeasy/connectivity';

  /// MethodChannel: `requestPermission`, `getPermissionStatus`.
  static const push = 'com.serveeasy/push';

  /// EventChannel: `{type: token|tokenError|message|tap, ...}`.
  static const appEvents = 'com.serveeasy/app-events';

  /// Platform view type for the MapKit provider map.
  static const providerMapViewType = 'com.serveeasy/provider-map';

  /// Per-instance channel of one provider map view.
  static String providerMap(int viewId) => 'com.serveeasy/provider-map/$viewId';
}
