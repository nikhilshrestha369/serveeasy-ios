import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:serveeasy/core/errors/app_exception.dart';
import 'package:serveeasy/core/network/api_client.dart';
import 'package:serveeasy/data/mock/mock_backend.dart';
import 'package:serveeasy/data/mock/mock_http_adapter.dart';
import 'package:serveeasy/data/models/booking.dart';
import 'package:serveeasy/data/remote/auth_api.dart';
import 'package:serveeasy/data/remote/bookings_api.dart';
import 'package:serveeasy/data/remote/services_api.dart';
import 'package:serveeasy/domain/booking_status.dart';

/// Exercises the REST contract through the real Dio stack (interceptors,
/// error mapping) with the mock backend plugged in as the HTTP adapter.
void main() {
  late MockBackend backend;
  late TokenHolder tokens;
  late int sessionExpiredCalls;
  late AuthApi auth;
  late ServicesApi services;
  late BookingsApi bookings;

  setUp(() {
    backend = MockBackend(autoConfirmDelay: null);
    tokens = TokenHolder();
    sessionExpiredCalls = 0;
    final dio = createDio(
      baseUrl: 'https://mock.serveeasy.local/api',
      tokens: tokens,
      onSessionExpired: () => sessionExpiredCalls++,
      adapter: MockHttpAdapter(
        backend,
        minLatency: Duration.zero,
        maxLatency: Duration.zero,
      ),
    );
    auth = AuthApi(dio);
    services = ServicesApi(dio);
    bookings = BookingsApi(dio);
  });

  tearDown(() => backend.dispose());

  Future<void> signIn() async {
    final session = await auth.login(
      email: MockBackend.demoEmail,
      password: MockBackend.demoPassword,
    );
    tokens.token = session.accessToken;
  }

  group('auth', () {
    test('login returns a token and user', () async {
      final session = await auth.login(
        email: MockBackend.demoEmail,
        password: MockBackend.demoPassword,
      );
      expect(session.accessToken, isNotEmpty);
      expect(session.user.email, MockBackend.demoEmail);
    });

    test('400 with field errors on bad input', () async {
      await expectLater(
        auth.login(email: 'not-an-email', password: 'short'),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.fieldErrors.keys,
            'fields',
            containsAll(['email', 'password']),
          ),
        ),
      );
    });

    test('wrong password is 401 but does not fire session expiry', () async {
      await expectLater(
        auth.login(email: MockBackend.demoEmail, password: 'WrongPass1'),
        throwsA(isA<UnauthorizedException>()),
      );
      expect(sessionExpiredCalls, 0);
    });

    test('registering an existing email is 409', () async {
      await expectLater(
        auth.register(
          name: 'Dup',
          email: MockBackend.demoEmail,
          password: 'Password123',
        ),
        throwsA(isA<ConflictException>()),
      );
    });
  });

  group('protected endpoints', () {
    test('no token -> 401', () async {
      await expectLater(
        services.list(const ServiceQuery(), page: 1),
        throwsA(isA<UnauthorizedException>()),
      );
    });

    test('expired token -> 401 and session-expired callback', () async {
      await signIn();
      backend.expireAllTokens();
      await expectLater(
        services.list(const ServiceQuery(), page: 1),
        throwsA(isA<UnauthorizedException>()),
      );
      expect(sessionExpiredCalls, 1);
    });

    test('forced 500 maps to ServerException once', () async {
      await signIn();
      backend.forceNextError(500);
      await expectLater(
        services.list(const ServiceQuery(), page: 1),
        throwsA(isA<ServerException>()),
      );
      final page = await services.list(const ServiceQuery(), page: 1);
      expect(page.items, isNotEmpty);
    });
  });

  group('services', () {
    setUp(signIn);

    test('paginates', () async {
      final first = await services.list(
        const ServiceQuery(),
        page: 1,
        size: 10,
      );
      expect(first.items.length, 10);
      expect(first.hasMore, isTrue);
      final last = await services.list(const ServiceQuery(), page: 3, size: 10);
      expect(last.hasMore, isFalse);
    });

    test('filters by search, category and price', () async {
      final result = await services.list(
        const ServiceQuery(category: 'Plumbing', maxPrice: 1500),
        page: 1,
      );
      expect(result.items, isNotEmpty);
      expect(result.items.every((s) => s.category == 'Plumbing'), isTrue);
      expect(result.items.every((s) => s.price <= 1500), isTrue);

      final search = await services.list(
        const ServiceQuery(search: 'drain'),
        page: 1,
      );
      expect(search.items.single.name, 'Blocked Drain Clearing');
    });

    test('sorts by distance when location is given', () async {
      final result = await services.list(
        const ServiceQuery(latitude: 27.7154, longitude: 85.3123),
        page: 1,
        size: 50,
      );
      final distances = result.items.map((s) => s.distanceKm!).toList();
      expect(distances, orderedEquals([...distances]..sort()));
      expect(distances.first, lessThan(0.1));
    });

    test('unknown service -> 404', () async {
      await expectLater(
        services.get('nope'),
        throwsA(isA<NotFoundException>()),
      );
    });
  });

  group('bookings', () {
    setUp(signIn);

    Future<Booking> bookFirstFreeSlot() async {
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final slots = await services.slots('s1', tomorrow);
      final free = slots.firstWhere((s) => s.isAvailable);
      return bookings.create(serviceId: 's1', slotStart: free.start);
    }

    test('create -> PENDING, then the slot is no longer available', () async {
      final booking = await bookFirstFreeSlot();
      expect(booking.status, BookingStatus.pending);

      final slots = await services.slots('s1', booking.slotStart.toLocal());
      final same = slots.firstWhere(
        (s) => s.start.isAtSameMomentAs(booking.slotStart),
      );
      expect(same.isAvailable, isFalse);

      await expectLater(
        bookings.create(serviceId: 's1', slotStart: booking.slotStart),
        throwsA(
          isA<ConflictException>().having((e) => e.code, 'code', 'SLOT_TAKEN'),
        ),
      );
    });

    test('losing the race returns 409 SLOT_TAKEN', () async {
      backend.loseNextBookingRace();
      await expectLater(bookFirstFreeSlot(), throwsA(isA<ConflictException>()));
    });

    test('inactive service cannot be booked', () async {
      // s8 (Geyser Installation) is seeded as inactive.
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      expect(await services.slots('s8', tomorrow), isEmpty);
    });

    test('cancel works for PENDING, 409 once COMPLETED', () async {
      final booking = await bookFirstFreeSlot();
      final cancelled = await bookings.cancel(booking.id);
      expect(cancelled.status, BookingStatus.cancelled);

      final completed = (await bookings.mine(
        statuses: [BookingStatus.completed],
        page: 1,
      )).items.first;
      await expectLater(
        bookings.cancel(completed.id),
        throwsA(isA<ConflictException>()),
      );
    });

    test('my bookings filters by status', () async {
      final upcoming = await bookings.mine(
        statuses: BookingTab.upcoming.statuses,
        page: 1,
      );
      expect(upcoming.items, isNotEmpty);
      expect(upcoming.items.every((b) => !b.status.isTerminal), isTrue);
    });

    test('admin status change is pushed on the socket', () async {
      final booking = await bookFirstFreeSlot();
      final events = backend
          .openSocket(tokens.token!)
          .map(
            (t) => BookingStatusEvent.fromJson(
              jsonDecode(t) as Map<String, dynamic>,
            ),
          );
      final first = events.first;
      backend.advanceBookingStatus(booking.id);
      final event = await first;
      expect(event.bookingId, booking.id);
      expect(event.status, BookingStatus.confirmed);
    });

    test('socket drop surfaces as an error', () async {
      final stream = backend.openSocket(tokens.token!);
      final done = expectLater(stream, emitsError(isA<SocketDropped>()));
      backend.dropSocketConnections();
      await done;
    });
  });
}
