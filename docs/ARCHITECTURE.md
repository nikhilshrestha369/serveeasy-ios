# Architecture

## Folder structure

```
lib/
  app/            composition root (dependencies.dart), app widget, deep links, push coordinator
  core/           config, logger, typed errors, Dio client + interceptors, connectivity,
                  native/ (Dart wrappers for the Swift channels)
  domain/         booking status rules (allowed transitions, tabs), categories
  data/
    models/       hand-written fromJson / toJson (no code generation)
    remote/       REST APIs (Dio) and the WebSocket client
    local/        Hive offline cache
    mock/         in-app mock backend (REST + WebSocket) plugged into Dio
    repositories/ the only thing the UI talks to: network-first, cache fallback
  presentation/   router, theme, ChangeNotifier state, screens, reusable widgets
packages/serveeasy_native/   local Flutter plugin with the Swift modules
```

Layers depend downward only: presentation -> repositories -> remote/local.
Screens never see Dio, Hive or a channel; every failure reaches them as one
sealed `AppException` type, so error UI is a `switch`.

## State management: Provider (ChangeNotifier)

Provider was chosen because it is the simplest option that still gives clear
ownership and testability: one `ChangeNotifier` per feature
(`SessionController`, `ServicesController`, `BookingsController`) created
once in `ServeEasyApp`, plus screen-scoped ones (`BookingDetailController`,
`BookingFormController`) created and disposed with their screen.
`context.watch` / `context.select` limit rebuilds to what changed.

How it scales to 30+ screens: keep one controller per feature, keep business
rules in `domain/` and repositories (not widgets), create short-lived
controllers per screen so subscriptions end with the screen, and use
`select` for narrow rebuilds. Two guards prevent common async bugs: a request
id drops stale responses (fast typing in search), and the 401 handler signs
out only once even if several requests fail together.

## Offline design

Repositories are network-first with a cache fallback. When online they call
the API and write the result to Hive (JSON strings in `Box<String>`, reusing
the model `toJson`). When offline, or when a request cannot reach the server,
they serve the cache and mark the result `fromCache`, which shows the offline
banner. Actions that need the server (book, cancel, slots) throw
`OfflineException` and their buttons are disabled. Controllers listen to
`ConnectivityService` and refresh automatically when the connection returns.
Bookings are cached by id and tabs filter by status locally, so a status
change moves a booking between tabs offline as well.

## Live updates (WebSocket)

`BookingSocketClient` keeps `/ws/bookings` open while signed in. After a drop
it reconnects with exponential backoff (1s, 2s, 4s... capped at 30s, ±20%
jitter); it pauses while offline (no battery spent retrying) and resumes
immediately when back. After a reconnect it signals a resync, and the lists
refetch because events may have been missed.

`BookingRepository.applyStatusEvent` decides what to do with each event:
older than or equal to the cached `updated_at` -> ignored (duplicate or out
of order); a legal next step -> applied locally; anything else (unknown
booking or a skipped step) -> the booking is fetched from the server. Every
change is saved to the cache and emitted on one `updates` stream that both
the list and the detail screen listen to.

The same reconnect code runs against the mock: the mock backend exposes a
fake socket stream, so drops and backoff can be shown in the demo.

## Platform channels and the platform view

All native code is Swift in a local plugin (`packages/serveeasy_native`), so
CocoaPods / Swift Package Manager compile it without editing the Runner
Xcode project. Channel names live in one Dart file and one constant per
Swift module.

| Feature | Channel | Notes |
|---|---|---|
| Keychain | MethodChannel `com.serveeasy/keychain` | `kSecClassGenericPassword`, `AfterFirstUnlockThisDeviceOnly`; runs off the main thread with `Task.detached`, replies on the main actor |
| Location | MethodChannel `.../location` + EventChannel `.../location/updates` | async/await around `CLLocationManager`; the stream starts on `onListen` and stops on `onCancel`; the Nearby tab cancels when it is hidden (`TickerMode`) |
| Map | platform view `com.serveeasy/provider-map` (`UiKitView`) + per-view MethodChannel `.../provider-map/<id>` | pins sent as creation params / `update`; `pinTapped` comes back to Dart; handler removed in `deinit` |
| Connectivity | EventChannel `com.serveeasy/connectivity` | `NWPathMonitor`; replaced the connectivity_plus package, whose current release needs Xcode 26.1+ |
| Push | MethodChannel `com.serveeasy/push` + EventChannel `com.serveeasy/app-events` | permission, APNs token, foreground messages and taps; events before Dart listens are buffered (cold start from a tap) |

Errors cross the bridge as `FlutterError` with stable codes
(`PERMISSION_DENIED`, `PERMISSION_RESTRICTED`, `LOCATION_UNAVAILABLE`,
`KEYCHAIN_ERROR`) and become `NativeException(code, message)` in Dart. A
missing plugin (Android preview) becomes `UNAVAILABLE`.

Deep links: `serveeasy://bookings/{id}` from Safari or `simctl openurl` use
Flutter's built-in deep linking and are mapped in the router's redirect;
notification taps send the payload's `link` through the push channel. Both
paths use the same `routeForLink`, and a link opened while signed out is
kept and opened after login.
