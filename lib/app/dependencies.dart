import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:path_provider/path_provider.dart';

import '../core/config/app_config.dart';
import '../core/connectivity/connectivity_service.dart';
import '../core/native/location_service.dart';
import '../core/native/push_service.dart';
import '../core/native/token_store.dart';
import '../core/network/api_client.dart';
import '../data/local/cache_store.dart';
import '../data/mock/mock_backend.dart';
import '../data/mock/mock_http_adapter.dart';
import '../data/remote/auth_api.dart';
import '../data/remote/booking_socket.dart';
import '../data/remote/bookings_api.dart';
import '../data/remote/services_api.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/booking_repository.dart';
import '../data/repositories/service_repository.dart';

/// Lets the Dio interceptor (created first) call the SessionController
/// (created later, in the widget tree) when a 401 arrives.
class SessionExpiryRelay {
  void Function()? handler;

  void notify() => handler?.call();
}

/// Builds the object graph once at startup: the composition root.
///
/// Everything below the UI is created here and handed to the widget tree
/// through Provider. Swapping mock for real is decided only in this file.
class AppDependencies {
  AppDependencies._({
    required this.config,
    required this.connectivity,
    required this.sessionExpiry,
    required this.auth,
    required this.services,
    required this.bookings,
    required this.mockBackend,
    required this.location,
    required this.push,
  });

  final AppConfig config;
  final ConnectivityService connectivity;
  final SessionExpiryRelay sessionExpiry;
  final AuthRepository auth;
  final ServiceRepository services;
  final BookingRepository bookings;

  /// Only in mock mode; drives the "Mock controls" panel.
  final MockBackend? mockBackend;
  final LocationService location;
  final PushService push;

  static Future<AppDependencies> create(AppConfig config) async {
    final directory = await getApplicationSupportDirectory();
    Hive.init(directory.path);
    final cache = await CacheStore.open();

    // Native Swift modules exist only on iOS. Elsewhere (the Android
    // preview, tests) simple stand-ins keep the app usable.
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;

    final connectivity = isIOS
        ? ConnectivityService.native()
        : ConnectivityService.assumeOnline();
    await connectivity.start();

    final backend = config.isMock ? MockBackend() : null;
    final tokens = TokenHolder();
    final sessionExpiry = SessionExpiryRelay();
    final dio = createDio(
      baseUrl: config.baseUrl,
      tokens: tokens,
      onSessionExpired: sessionExpiry.notify,
      adapter: backend == null ? null : MockHttpAdapter(backend),
    );
    final socket = BookingSocketClient(
      connect: backend == null
          ? webSocketConnector(config.wsUrl)
          : mockSocketConnector(backend),
    );

    return AppDependencies._(
      config: config,
      connectivity: connectivity,
      sessionExpiry: sessionExpiry,
      mockBackend: backend,
      location: isIOS ? NativeLocationService() : const FixedLocationService(),
      push: isIOS ? NativePushService() : const NoopPushService(),
      auth: AuthRepository(
        api: AuthApi(dio),
        tokenStore: isIOS ? KeychainTokenStore() : InMemoryTokenStore(),
        tokens: tokens,
        cache: cache,
      ),
      services: ServiceRepository(
        api: ServicesApi(dio),
        cache: cache,
        connectivity: connectivity,
      ),
      bookings: BookingRepository(
        api: BookingsApi(dio),
        cache: cache,
        connectivity: connectivity,
        socket: socket,
      ),
    );
  }
}
