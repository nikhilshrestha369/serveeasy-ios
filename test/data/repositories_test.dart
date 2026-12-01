import 'package:flutter_test/flutter_test.dart';
import 'package:serveeasy/core/errors/app_exception.dart';
import 'package:serveeasy/data/models/booking.dart';
import 'package:serveeasy/data/remote/services_api.dart';
import 'package:serveeasy/domain/booking_status.dart';

import '../helpers/test_graph.dart';

void main() {
  late TestGraph graph;

  setUp(() async {
    graph = await TestGraph.create();
    await graph.signIn();
  });

  tearDown(() => graph.dispose());

  Future<Booking> createBooking() async {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final slots = await graph.services.slots('s1', tomorrow);
    final free = slots.firstWhere((s) => s.isAvailable);
    return graph.bookings.create(serviceId: 's1', slotStart: free.start);
  }

  group('AuthRepository', () {
    test('login stores the token in the token store, not the cache', () async {
      expect(await graph.tokenStore.read(), isNotNull);
      expect(graph.tokens.token, await graph.tokenStore.read());
      expect(graph.cache.readSession()!.user.email, 'demo@serveeasy.app');
    });

    test('restoreSession returns the saved user', () async {
      graph.tokens.token = null; // simulate a cold start
      final user = await graph.auth.restoreSession();
      expect(user?.email, 'demo@serveeasy.app');
      expect(graph.tokens.token, isNotNull);
    });

    test('restoreSession drops an expired session', () async {
      await graph.dispose();
      graph = await TestGraph.create(
        clock: () => DateTime.now().add(const Duration(hours: 2)),
      );
      await graph.signIn(); // token lifetime is 1 hour
      expect(await graph.auth.restoreSession(), isNull);
      expect(await graph.tokenStore.read(), isNull);
    });

    test('logout clears token, cache and memory', () async {
      await graph.bookings.fetchTab(BookingTab.upcoming);
      await graph.auth.logout();
      expect(graph.tokens.token, isNull);
      expect(await graph.tokenStore.read(), isNull);
      expect(graph.cache.readSession(), isNull);
      expect(graph.cache.readAllBookings(), isEmpty);
    });
  });

  group('ServiceRepository offline', () {
    test('serves the cached list when offline', () async {
      const query = ServiceQuery(category: 'Cleaning');
      final online = await graph.services.fetchPage(query, page: 1);
      expect(online.fromCache, isFalse);

      graph.connectivity.setSimulatedOffline(true);
      final offline = await graph.services.fetchPage(query, page: 1);
      expect(offline.fromCache, isTrue);
      expect(offline.items.map((s) => s.id), online.items.map((s) => s.id));
    });

    test('appended pages are cached too', () async {
      const query = ServiceQuery();
      await graph.services.fetchPage(query, page: 1);
      await graph.services.fetchPage(query, page: 2);
      graph.connectivity.setSimulatedOffline(true);
      final offline = await graph.services.fetchPage(query, page: 1);
      expect(offline.items.length, 20);
    });

    test('a query never fetched online throws OfflineException', () async {
      graph.connectivity.setSimulatedOffline(true);
      await expectLater(
        graph.services.fetchPage(const ServiceQuery(search: 'x'), page: 1),
        throwsA(isA<OfflineException>()),
      );
    });
  });

  group('BookingRepository', () {
    test('offline: tabs come from the cache and writes are blocked', () async {
      final online = await graph.bookings.fetchTab(BookingTab.upcoming);
      graph.connectivity.setSimulatedOffline(true);

      final offline = await graph.bookings.fetchTab(BookingTab.upcoming);
      expect(offline.fromCache, isTrue);
      expect(offline.items.map((b) => b.id), online.items.map((b) => b.id));

      await expectLater(
        graph.bookings.cancel(online.items.first),
        throwsA(isA<OfflineException>()),
      );
    });

    test('cancel of a completed booking is rejected locally', () async {
      final completed = (await graph.bookings.fetchTab(
        BookingTab.completed,
      )).items.first;
      graph.connectivity.setSimulatedOffline(true); // proves no request
      await expectLater(
        graph.bookings.cancel(completed),
        throwsA(isA<ConflictException>()),
      );
    });

    test('create and cancel are published on updates', () async {
      final updates = <Booking>[];
      final sub = graph.bookings.updates.listen(updates.add);
      final booking = await createBooking();
      await graph.bookings.cancel(booking);
      await pumpEventQueue();
      expect(updates.map((b) => b.status), [
        BookingStatus.pending,
        BookingStatus.cancelled,
      ]);
      await sub.cancel();
    });

    test('live socket event updates the cache and emits', () async {
      final booking = await createBooking();
      await graph.startLive();

      final next = graph.bookings.updates.firstWhere(
        (b) => b.id == booking.id && b.status == BookingStatus.confirmed,
      );
      graph.backend.advanceBookingStatus(booking.id);
      final updated = await next;

      expect(updated.history.length, 2);
      expect(
        graph.cache.readBooking(booking.id)!.status,
        BookingStatus.confirmed,
      );
    });

    test('stale or duplicate events are ignored', () async {
      final booking = await createBooking();
      final updates = <Booking>[];
      final sub = graph.bookings.updates.listen(updates.add);

      await graph.bookings.applyStatusEvent(
        BookingStatusEvent(
          bookingId: booking.id,
          status: BookingStatus.confirmed,
          updatedAt: booking.updatedAt.subtract(const Duration(minutes: 1)),
        ),
      );
      await pumpEventQueue();
      expect(updates, isEmpty);
      expect(
        graph.cache.readBooking(booking.id)!.status,
        BookingStatus.pending,
      );
      await sub.cancel();
    });

    test('an event that skips a step triggers a refetch', () async {
      final booking = await createBooking();
      // Admin moves it twice while we are not listening.
      graph.backend
        ..advanceBookingStatus(booking.id)
        ..advanceBookingStatus(booking.id);

      // PENDING -> IN_PROGRESS is not a legal single step, so the repository
      // must fetch the full booking instead of guessing.
      await graph.bookings.applyStatusEvent(
        BookingStatusEvent(
          bookingId: booking.id,
          status: BookingStatus.inProgress,
          updatedAt: DateTime.now().add(const Duration(seconds: 1)),
        ),
      );
      final cached = graph.cache.readBooking(booking.id)!;
      expect(cached.status, BookingStatus.inProgress);
      expect(cached.history.map((h) => h.status), [
        BookingStatus.pending,
        BookingStatus.confirmed,
        BookingStatus.inProgress,
      ]);
    });
  });
}
