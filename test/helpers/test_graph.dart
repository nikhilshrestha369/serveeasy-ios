import 'dart:async';
import 'dart:io';

import 'package:hive_ce/hive_ce.dart';
import 'package:serveeasy/core/connectivity/connectivity_service.dart';
import 'package:serveeasy/core/native/token_store.dart';
import 'package:serveeasy/core/network/api_client.dart';
import 'package:serveeasy/data/local/cache_store.dart';
import 'package:serveeasy/data/mock/mock_backend.dart';
import 'package:serveeasy/data/mock/mock_http_adapter.dart';
import 'package:serveeasy/data/remote/auth_api.dart';
import 'package:serveeasy/data/remote/booking_socket.dart';
import 'package:serveeasy/data/remote/bookings_api.dart';
import 'package:serveeasy/data/remote/services_api.dart';
import 'package:serveeasy/data/repositories/auth_repository.dart';
import 'package:serveeasy/data/repositories/booking_repository.dart';
import 'package:serveeasy/data/repositories/service_repository.dart';

/// The real data stack wired against the in-app mock backend and a Hive
/// folder in the temp directory. Tests drive it like the app does.
class TestGraph {
  TestGraph._({
    required this.backend,
    required this.tokens,
    required this.tokenStore,
    required this.connectivity,
    required this.cache,
    required this.socket,
    required this.auth,
    required this.services,
    required this.bookings,
    required this.bookingsApi,
  });

  static bool _hiveReady = false;

  /// Hook for the 401 callback (a SessionController in some tests).
  void Function() onSessionExpired = () {};

  final MockBackend backend;
  final TokenHolder tokens;
  final InMemoryTokenStore tokenStore;
  final ConnectivityService connectivity;
  final CacheStore cache;
  final BookingSocketClient socket;
  final AuthRepository auth;
  final ServiceRepository services;
  final BookingRepository bookings;
  final BookingsApi bookingsApi;

  static Future<TestGraph> create({DateTime Function()? clock}) async {
    if (!_hiveReady) {
      Hive.init(Directory.systemTemp.createTempSync('serveeasy_test').path);
      _hiveReady = true;
    }
    final backend = MockBackend(autoConfirmDelay: null);
    final tokens = TokenHolder();
    late final TestGraph graph;
    final dio = createDio(
      baseUrl: 'https://mock.serveeasy.local/api',
      tokens: tokens,
      onSessionExpired: () => graph.onSessionExpired(),
      adapter: MockHttpAdapter(
        backend,
        minLatency: Duration.zero,
        maxLatency: Duration.zero,
      ),
    );
    final connectivity = ConnectivityService(
      checkOnline: () async => true,
      onlineChanges: const Stream.empty(),
    );
    await connectivity.start();
    final cache = await CacheStore.open();
    final tokenStore = InMemoryTokenStore();
    final socket = BookingSocketClient(
      connect: mockSocketConnector(backend),
      initialBackoff: const Duration(milliseconds: 10),
    );
    final bookingsApi = BookingsApi(dio);
    graph = TestGraph._(
      backend: backend,
      tokens: tokens,
      tokenStore: tokenStore,
      connectivity: connectivity,
      cache: cache,
      socket: socket,
      auth: AuthRepository(
        api: AuthApi(dio),
        tokenStore: tokenStore,
        tokens: tokens,
        cache: cache,
        clock: clock,
      ),
      services: ServiceRepository(
        api: ServicesApi(dio),
        cache: cache,
        connectivity: connectivity,
      ),
      bookings: BookingRepository(
        api: bookingsApi,
        cache: cache,
        connectivity: connectivity,
        socket: socket,
      ),
      bookingsApi: bookingsApi,
    );
    return graph;
  }

  Future<void> signIn() => auth.login(
    email: MockBackend.demoEmail,
    password: MockBackend.demoPassword,
  );

  /// Starts the live socket and waits until it is connected.
  Future<void> startLive() async {
    bookings.startLiveUpdates(tokens.token!);
    if (bookings.liveStatus != SocketStatus.connected) {
      await bookings.liveStatusChanges.firstWhere(
        (s) => s == SocketStatus.connected,
      );
    }
  }

  Future<void> dispose() async {
    bookings.dispose();
    socket.dispose();
    backend.dispose();
    connectivity.dispose();
    await Hive.deleteFromDisk();
  }
}
