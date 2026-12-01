# ServeEasy iOS

Customer app for a service booking system, built in **Flutter** for iPhone
and iPad, with **native Swift modules** for Keychain, Core Location, a MapKit
platform view and push notifications.

Customers sign in, browse and search services, see nearby providers on a
map, book a time slot, track and cancel bookings, and get live status updates
over a WebSocket and through push notifications. It works offline with
cached data.

- Architecture write-up: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- Native modules: [packages/serveeasy_native](packages/serveeasy_native)

## Versions

| Tool | Version |
|---|---|
| Flutter | 3.44.0 (stable), Dart 3.12 |
| Xcode | 15 or later (CI builds with the Xcode on `macos-15`) |
| iOS deployment target | 13.0 |
| Swift | 5.9+ toolchain, Swift 5 language mode |

## Run on the iOS Simulator

```bash
flutter pub get
open -a Simulator

# iPhone
flutter run -d "iPhone 16"

# iPad (shows the list-detail split layout in both orientations)
flutter run -d "iPad Pro 13-inch (M4)"
```

`flutter devices` lists the exact simulator names on your Mac.

CI also builds a Simulator `.app` on every push (GitHub Actions →
*Runner-simulator* artifact). To install it without building:

```bash
unzip Runner-simulator.zip
xcrun simctl install booted Runner.app
xcrun simctl launch booted com.serveeasy.serveeasy
```

## Mock backend and credentials

By default the app runs against an **in-app mock backend**
(`lib/data/mock/`). It implements the REST contract and the WebSocket, with
simulated latency and realistic errors (400, 401, 404, 409, 500). Nothing has
to be started.

| Email | Password |
|---|---|
| `demo@serveeasy.app` | `Password123` |

The login screen has a **Fill** button for this account. You can also
register a new account (mock data lives in memory and resets on restart).

**Mock controls** (Profile tab, mock mode only) trigger every scenario on
demand: simulate offline, an admin status change pushed over the socket, a
socket drop with reconnect, an expired session (401), a server error (500),
and losing a slot to another customer (409). New bookings are confirmed by
the mock "admin" about 8 seconds after they are created.

### Switching to a real API

```bash
flutter run \
  --dart-define=API_MODE=real \
  --dart-define=BASE_URL=https://api.example.com \
  --dart-define=WS_URL=wss://api.example.com/ws/bookings
```

Only `lib/app/dependencies.dart` decides mock vs real: in real mode the mock
HTTP adapter and fake socket are simply not installed.

## Push notifications and deep links (no paid Apple account needed)

Sample payloads are in [`push/`](push). With the app installed on a booted
Simulator and the demo account signed in:

```bash
# Push: "booking confirmed" and "status changed"
xcrun simctl push booted com.serveeasy.serveeasy push/booking_confirmed.apns
xcrun simctl push booted com.serveeasy.serveeasy push/status_changed.apns

# Deep link (same as opening it from Safari)
xcrun simctl openurl booted "serveeasy://bookings/b1000"
```

- App in the **foreground**: the banner is shown and the booking is
  refreshed.
- App in the **background** or **closed**: tapping the notification opens
  the booking detail through `serveeasy://bookings/{id}`.
- Signed out: the link is kept and opened right after login.
- Permission is asked after the first booking, with a short explanation
  first. If it is denied, the app explains that live status still works.

On a real device APNs also needs the Push Notifications capability and a
signing team. Registration fails on the Simulator without one, which is
expected; `simctl push` still delivers.

## Tests and checks

```bash
flutter analyze
dart format --output=none --set-exit-if-changed lib test
flutter test
```

80 tests cover:
- model parsing
- booking status rules
- the mock API through the real Dio stack
- repositories: offline fallback, live events, stale and skipped events
- the WebSocket reconnect backoff (with `fake_async`)
- state controllers, including the 401 sign-out
- the booking form 409 path
- deep-link parsing
- widget tests for login validation and the booking list states

CI (`.github/workflows/ci.yml`) runs format, analyze and tests on Linux, then
builds the app for the iOS Simulator on macOS, which compiles the Swift
modules.

## Features vs the brief

- **Auth:**
  - Validated login and registration.
  - The JWT is added by a Dio interceptor and stored in the Keychain through Swift.
  - A 401 signs the user out and returns to login.
  - Logout clears the Keychain, the cache and the in-memory state.
- **Services:**
  - Infinite scroll and pull-to-refresh.
  - Debounced search, plus category and price filters.
  - "Nearest first" uses native location.
  - Inactive services are shown as unavailable.
  - The detail screen shows the provider and their location.
- **Nearby:** a MapKit `UiKitView` with pins and a tap callback, next to a provider list. Location updates stop when the tab is hidden.
- **Bookings:**
  - Book by picking a date and a free slot, with notes and a confirmation step.
  - Upcoming, Completed and Cancelled tabs.
  - The detail screen has a status timeline.
  - Cancel is offered only for PENDING and CONFIRMED.
  - Live status updates over the WebSocket, with reconnect backoff.
- **Offline:** cached services and bookings, an offline banner, server-only actions blocked, and an automatic refresh when the connection returns.
- **UI:**
  - Light and dark mode, Material 3 tuned for iOS.
  - List-detail split on iPad with a navigation rail.
  - Dynamic Type safe (scrollable layouts).
  - VoiceOver labels on icon buttons, cards and status chips.
  - Lazy lists; images cached and decoded at display size.
- **Connectivity:** native `NWPathMonitor` in Swift, so the app builds with Xcode 15+. The `connectivity_plus` package was dropped because its current release needs Xcode 26.1.
- **Logging:** a small wrapper that redacts tokens and emails.

## Android preview

The native modules are iOS-only (as the brief asks). To preview the Flutter
UI on Android, the app uses simple stand-ins there:
- an in-memory token store
- connectivity assumed online (the Mock controls can still simulate offline)
- a fixed location in Kathmandu
- a schematic map instead of MapKit
- no push notifications

`dependencies.dart` chooses them when the platform is not iOS.
