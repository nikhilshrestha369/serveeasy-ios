import 'dart:async';
import 'dart:collection';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:serveeasy/core/connectivity/connectivity_service.dart';
import 'package:serveeasy/data/models/service.dart';
import 'package:serveeasy/data/remote/services_api.dart';
import 'package:serveeasy/data/repositories/service_repository.dart';
import 'package:serveeasy/domain/booking_status.dart';
import 'package:serveeasy/presentation/state/bookings_controller.dart';
import 'package:serveeasy/presentation/state/services_controller.dart';
import 'package:serveeasy/presentation/state/session_controller.dart';

import '../helpers/test_graph.dart';

class _MockServiceRepository extends Mock implements ServiceRepository {}

ServiceItem _service(String id) => ServiceItem.fromJson({
  'id': id,
  'name': 'Service $id',
  'description': '',
  'category': 'Cleaning',
  'price': 100,
  'duration_minutes': 60,
  'is_active': true,
  'image_url': null,
  'rating': 4,
  'provider': {'id': 'p', 'name': 'P', 'address': 'A', 'lat': 0, 'lng': 0},
});

void main() {
  group('ServicesController', () {
    late _MockServiceRepository repository;
    late ConnectivityService connectivity;
    late Queue<Completer<ServicesPage>> pending;

    setUpAll(() => registerFallbackValue(const ServiceQuery()));

    setUp(() {
      repository = _MockServiceRepository();
      connectivity = ConnectivityService(
        checkOnline: () async => true,
        onlineChanges: const Stream.empty(),
      );
      pending = Queue();
      when(
        () => repository.fetchPage(any(), page: any(named: 'page')),
      ).thenAnswer((_) {
        final completer = Completer<ServicesPage>();
        pending.add(completer);
        return completer.future;
      });
    });

    ServicesPage pageOf(List<String> ids, {bool hasMore = false}) =>
        ServicesPage(
          items: ids.map(_service).toList(),
          page: 1,
          hasMore: hasMore,
          fromCache: false,
        );

    test('a slow older response cannot overwrite a newer one', () async {
      final controller = ServicesController(repository, connectivity);
      unawaited(controller.loadFirstPage()); // request A
      controller.setCategory('Plumbing'); // request B
      final a = pending.removeFirst();
      final b = pending.removeFirst();

      b.complete(pageOf(['plumbing-1']));
      await pumpEventQueue();
      a.complete(pageOf(['everything-1']));
      await pumpEventQueue();

      expect(controller.items.map((s) => s.id), ['plumbing-1']);
      expect(controller.isLoading, isFalse);
    });

    test('search is debounced: typing "plumb" sends one request', () {
      fakeAsync((async) {
        final controller = ServicesController(repository, connectivity);
        for (final text in ['p', 'pl', 'plu', 'plum', 'plumb']) {
          controller.search(text);
          async.elapse(const Duration(milliseconds: 100));
        }
        verifyNever(
          () => repository.fetchPage(any(), page: any(named: 'page')),
        );

        async.elapse(ServicesController.searchDebounce);
        final captured = verify(
          () => repository.fetchPage(captureAny(), page: 1),
        ).captured;
        expect(captured.single, isA<ServiceQuery>());
        expect((captured.single as ServiceQuery).search, 'plumb');
      });
    });

    test('empty state after a successful empty load', () async {
      final controller = ServicesController(repository, connectivity);
      final load = controller.loadFirstPage();
      pending.removeFirst().complete(pageOf([]));
      await load;
      expect(controller.isEmpty, isTrue);
    });
  });

  group('BookingsController (real repository)', () {
    late TestGraph graph;
    late BookingsController controller;

    setUp(() async {
      graph = await TestGraph.create();
      await graph.signIn();
      controller = BookingsController(graph.bookings, graph.connectivity);
    });

    tearDown(() async {
      controller.dispose();
      await graph.dispose();
    });

    test('cancelling moves a booking from Upcoming to Cancelled', () async {
      await controller.load(BookingTab.upcoming);
      await controller.load(BookingTab.cancelled);
      final target = controller
          .tab(BookingTab.upcoming)
          .items
          .firstWhere((b) => b.canCancel);
      final cancelledBefore = controller.tab(BookingTab.cancelled).items.length;

      await controller.cancel(target);
      await pumpEventQueue();

      expect(
        controller.tab(BookingTab.upcoming).items.map((b) => b.id),
        isNot(contains(target.id)),
      );
      expect(
        controller.tab(BookingTab.cancelled).items.length,
        cancelledBefore + 1,
      );
      expect(controller.isCancelling(target.id), isFalse);
    });

    test('a live status change updates the list in place', () async {
      await controller.load(BookingTab.upcoming);
      await graph.startLive();
      final pending = controller
          .tab(BookingTab.upcoming)
          .items
          .firstWhere((b) => b.status == BookingStatus.pending);

      final changed = graph.bookings.updates.first;
      graph.backend.advanceBookingStatus(pending.id);
      await changed;

      final updated = controller
          .tab(BookingTab.upcoming)
          .items
          .firstWhere((b) => b.id == pending.id);
      expect(updated.status, BookingStatus.confirmed);
    });

    test(
      'offline shows cached data, then refreshes when back online',
      () async {
        await controller.load(BookingTab.upcoming);
        graph.connectivity.setSimulatedOffline(true);
        await controller.refresh(BookingTab.upcoming);
        expect(controller.tab(BookingTab.upcoming).fromCache, isTrue);

        graph.connectivity.setSimulatedOffline(false);
        await pumpEventQueue();
        expect(controller.tab(BookingTab.upcoming).fromCache, isFalse);
      },
    );
  });

  group('SessionController', () {
    late TestGraph graph;
    late SessionController session;

    setUp(() async {
      graph = await TestGraph.create();
      session = SessionController(auth: graph.auth, bookings: graph.bookings);
      graph.onSessionExpired = session.onSessionExpired;
    });

    tearDown(() => graph.dispose());

    test('restore without a stored session is unauthenticated', () async {
      await session.restore();
      expect(session.status, SessionStatus.unauthenticated);
    });

    test('a 401 on a protected call signs the user out', () async {
      await session.login(email: 'demo@serveeasy.app', password: 'Password123');
      expect(session.status, SessionStatus.authenticated);

      graph.backend.expireAllTokens();
      await expectLater(
        graph.bookings.fetchTab(BookingTab.upcoming),
        throwsA(anything),
      );
      await pumpEventQueue();

      expect(session.status, SessionStatus.unauthenticated);
      expect(session.sessionExpired, isTrue);
      expect(graph.tokens.token, isNull);
      expect(graph.cache.readAllBookings(), isEmpty);
    });
  });
}
