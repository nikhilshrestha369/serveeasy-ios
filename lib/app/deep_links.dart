import 'package:go_router/go_router.dart';

import '../presentation/router/routes.dart';

/// Maps an incoming link to an app route, or null if we do not handle it.
///
/// - Custom scheme: `serveeasy://bookings/{id}` (host is "bookings")
/// - Universal Link: `https://serveeasy.app/bookings/{id}`
String? routeForLink(Uri uri) {
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (uri.scheme == 'serveeasy' &&
      uri.host == 'bookings' &&
      segments.length == 1) {
    return Routes.bookingDetail(segments.single);
  }
  if (uri.scheme == 'https' &&
      uri.host == 'serveeasy.app' &&
      segments.length == 2 &&
      segments.first == 'bookings') {
    return Routes.bookingDetail(segments.last);
  }
  return null;
}

/// Opens deep links.
///
/// - Safari / `xcrun simctl openurl`: iOS hands the URL to Flutter's built-in
///   deep linking (`FlutterDeepLinkingEnabled`), and the router's redirect
///   maps it with [routeForLink].
/// - Notification taps: the native push module sends the payload's `link`,
///   and [open] is called.
/// Both use [routeForLink]. If the user is signed out, the route is kept and
/// opened right after login.
class DeepLinkController {
  GoRouter? _router;
  bool Function() _isSignedIn = () => false;
  String? _pending;

  void attach(GoRouter router, {required bool Function() isSignedIn}) {
    _router = router;
    _isSignedIn = isSignedIn;
  }

  /// Returns false if the link is not one of ours.
  bool open(Uri uri) {
    final route = routeForLink(uri);
    if (route == null) return false;
    final router = _router;
    if (router != null && _isSignedIn()) {
      router.go(route);
    } else {
      _pending = route;
    }
    return true;
  }

  /// Called by the router's redirect when a link arrives through Flutter's
  /// own deep linking (Safari, `xcrun simctl openurl`) while signed out.
  void keepPending(String route) => _pending = route;

  /// Called by the router's redirect after login.
  String? takePending() {
    final route = _pending;
    _pending = null;
    return route;
  }
}
