# serveeasy_native

Local Flutter plugin with the native iOS (Swift) modules used by ServeEasy.

| Swift file | Channel | What it does |
|---|---|---|
| `KeychainModule.swift` | `com.serveeasy/keychain` (Method) | Save / read / delete the JWT with Keychain Services (`kSecClassGenericPassword`) |
| `LocationModule.swift` | `com.serveeasy/location` (Method), `com.serveeasy/location/updates` (Event) | When-in-use permission, one-off location, streamed updates that stop when Dart cancels |
| `ProviderMapView.swift` | platform view `com.serveeasy/provider-map`, `com.serveeasy/provider-map/<id>` (Method) | `MKMapView` with provider pins; pin taps are sent back to Dart |
| `ConnectivityModule.swift` | `com.serveeasy/connectivity` (Event) | `NWPathMonitor` online/offline; runs only while Dart listens |
| `AppEvents.swift` | `com.serveeasy/push` (Method), `com.serveeasy/app-events` (Event) | Notification permission, APNs token, foreground messages and taps |
| `NativeError.swift` | – | Typed errors (`PERMISSION_DENIED`, `LOCATION_UNAVAILABLE`, `KEYCHAIN_ERROR`, ...) sent as `FlutterError` |

It is a plugin (rather than files in `ios/Runner`) so CocoaPods and Swift
Package Manager compile every file in `Sources/` automatically, without
editing the Runner Xcode project.
