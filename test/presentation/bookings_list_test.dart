import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:serveeasy/core/connectivity/connectivity_service.dart';
import 'package:serveeasy/core/errors/app_exception.dart';
import 'package:serveeasy/data/models/booking.dart';
import 'package:serveeasy/data/remote/booking_socket.dart';
import 'package:serveeasy/data/repositories/booking_repository.dart';
import 'package:serveeasy/domain/booking_status.dart';
import 'package:serveeasy/presentation/screens/bookings/bookings_screen.dart';
import 'package:serveeasy/presentation/state/bookings_controller.dart';

class _MockBookingRepository extends Mock implements BookingRepository {}

Booking _booking(String id, BookingStatus status) {
  final start = DateTime.utc(2026, 12, 10, 4);
  return Booking(
    id: id,
    serviceId: 's1',
    serviceName: 'Deep Home Cleaning',
    providerName: 'Sparkle Home Care',
    slotStart: start,
    slotEnd: start.add(const Duration(hours: 1)),
    price: 4500,
    status: status,
    createdAt: start,
    updatedAt: start,
    history: [StatusChange(status: status, at: start)],
  );
}

void main() {
  late _MockBookingRepository repository;
  late ConnectivityService connectivity;
  late Completer<BookingsPage> upcoming;

  setUpAll(() => registerFallbackValue(BookingTab.upcoming));

  setUp(() {
    repository = _MockBookingRepository();
    connectivity = ConnectivityService(
      checkOnline: () async => true,
      onlineChanges: const Stream.empty(),
    );
    when(() => repository.updates).thenAnswer((_) => const Stream.empty());
    when(() => repository.resyncNeeded).thenAnswer((_) => const Stream.empty());
    when(
      () => repository.liveStatusChanges,
    ).thenAnswer((_) => const Stream.empty());
    when(() => repository.liveStatus).thenReturn(SocketStatus.connected);
    when(
      () => repository.fetchTab(BookingTab.upcoming),
    ).thenAnswer((_) => upcoming.future);
    // Other tabs are not visible in these tests.
    when(
      () => repository.fetchTab(any(), page: any(named: 'page')),
    ).thenAnswer((_) => upcoming.future);
  });

  Future<void> pumpList(WidgetTester tester) async {
    // Created inside the test's fake-async zone so completing it is seen by
    // tester.pump().
    upcoming = Completer();
    final controller = BookingsController(repository, connectivity);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: connectivity),
          Provider<BookingRepository>.value(value: repository),
          ChangeNotifierProvider.value(value: controller),
        ],
        child: const MaterialApp(home: BookingsListPane()),
      ),
    );
    await tester.pump(); // runs the post-frame callback that starts loading
  }

  testWidgets('shows a loader, then the bookings', (tester) async {
    await pumpList(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Live'), findsOneWidget);

    upcoming.complete(
      BookingsPage(
        items: [_booking('b1', BookingStatus.confirmed)],
        page: 1,
        hasMore: false,
        fromCache: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Deep Home Cleaning'), findsOneWidget);
    expect(find.text('Confirmed'), findsOneWidget);
  });

  testWidgets('empty state offers to browse services', (tester) async {
    await pumpList(tester);
    upcoming.complete(
      const BookingsPage(items: [], page: 1, hasMore: false, fromCache: false),
    );
    await tester.pumpAndSettle();

    expect(find.text('No upcoming bookings'), findsOneWidget);
    expect(find.text('Browse services'), findsOneWidget);
  });

  testWidgets('error state shows the message and retries', (tester) async {
    await pumpList(tester);
    upcoming.completeError(const ServerException());
    await tester.pumpAndSettle();

    expect(find.text('Server problem'), findsOneWidget);

    upcoming = Completer()
      ..complete(
        BookingsPage(
          items: [_booking('b2', BookingStatus.pending)],
          page: 1,
          hasMore: false,
          fromCache: false,
        ),
      );
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Pending'), findsOneWidget);
  });

  testWidgets('offline banner appears when the connection drops', (
    tester,
  ) async {
    await pumpList(tester);
    upcoming.complete(
      BookingsPage(
        items: [_booking('b1', BookingStatus.confirmed)],
        page: 1,
        hasMore: false,
        fromCache: true,
      ),
    );
    connectivity.setSimulatedOffline(true);
    await tester.pumpAndSettle();

    expect(find.text('You are offline. Showing saved data.'), findsOneWidget);
    expect(find.text('Deep Home Cleaning'), findsOneWidget);
  });
}
