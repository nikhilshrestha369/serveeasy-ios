import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/config/app_config.dart';
import '../core/connectivity/connectivity_service.dart';
import '../core/native/location_service.dart';
import '../data/mock/mock_backend.dart';
import '../data/repositories/booking_repository.dart';
import '../data/repositories/service_repository.dart';
import '../presentation/router/app_router.dart';
import '../presentation/state/bookings_controller.dart';
import '../presentation/state/services_controller.dart';
import '../presentation/state/session_controller.dart';
import '../presentation/theme/app_theme.dart';
import 'deep_links.dart';
import 'dependencies.dart';
import 'push_coordinator.dart';

/// Root widget. Creates the app-wide controllers once, exposes them and the
/// repositories through Provider, and owns the router.
class ServeEasyApp extends StatefulWidget {
  const ServeEasyApp({super.key, required this.dependencies});

  final AppDependencies dependencies;

  @override
  State<ServeEasyApp> createState() => _ServeEasyAppState();
}

class _ServeEasyAppState extends State<ServeEasyApp> {
  AppDependencies get _deps => widget.dependencies;

  late final SessionController _session;
  late final ServicesController _services;
  late final BookingsController _bookings;
  late final DeepLinkController _deepLinks;
  late final PushCoordinator _push;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _session = SessionController(auth: _deps.auth, bookings: _deps.bookings);
    _services = ServicesController(_deps.services, _deps.connectivity);
    _bookings = BookingsController(_deps.bookings, _deps.connectivity);
    _deepLinks = DeepLinkController();
    bool isSignedIn() => _session.status == SessionStatus.authenticated;
    _push = PushCoordinator(
      push: _deps.push,
      auth: _deps.auth,
      bookings: _deps.bookings,
      deepLinks: _deepLinks,
      isSignedIn: isSignedIn,
    );
    _router = createRouter(
      session: _session,
      deepLinks: _deepLinks,
      onBookingCreated: _push.askAfterBooking,
    );
    _deepLinks.attach(_router, isSignedIn: isSignedIn);
    _push.start();

    _deps.sessionExpiry.handler = _session.onSessionExpired;
    _session.addListener(_onSessionChanged);
    unawaited(_session.restore());
  }

  /// Logout clears in-memory state too, so the next user never sees the
  /// previous user's lists.
  void _onSessionChanged() {
    switch (_session.status) {
      case SessionStatus.unauthenticated:
        _services.reset();
        _bookings.reset();
      case SessionStatus.authenticated:
        unawaited(_push.onSignedIn());
      case SessionStatus.unknown:
        break;
    }
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    _deps.sessionExpiry.handler = null;
    _router.dispose();
    _push.dispose();
    _session.dispose();
    _services.dispose();
    _bookings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      Provider<AppConfig>.value(value: _deps.config),
      Provider<MockBackend?>.value(value: _deps.mockBackend),
      Provider<ServiceRepository>.value(value: _deps.services),
      Provider<BookingRepository>.value(value: _deps.bookings),
      Provider<DeepLinkController>.value(value: _deepLinks),
      Provider<LocationService>.value(value: _deps.location),
      ChangeNotifierProvider<ConnectivityService>.value(
        value: _deps.connectivity,
      ),
      ChangeNotifierProvider<SessionController>.value(value: _session),
      ChangeNotifierProvider<ServicesController>.value(value: _services),
      ChangeNotifierProvider<BookingsController>.value(value: _bookings),
    ],
    child: MaterialApp.router(
      title: 'ServeEasy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      routerConfig: _router,
    ),
  );
}
