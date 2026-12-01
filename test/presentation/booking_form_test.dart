import 'package:flutter_test/flutter_test.dart';
import 'package:serveeasy/core/errors/app_exception.dart';
import 'package:serveeasy/core/native/push_service.dart';
import 'package:serveeasy/domain/booking_status.dart';
import 'package:serveeasy/presentation/state/booking_form_controller.dart';

import '../helpers/test_graph.dart';

void main() {
  late TestGraph graph;
  late BookingFormController form;

  setUp(() async {
    graph = await TestGraph.create();
    await graph.signIn();
    form = BookingFormController(
      services: graph.services,
      bookings: graph.bookings,
      serviceId: 's1',
    );
  });

  tearDown(() async {
    form.dispose();
    await graph.dispose();
  });

  test('offers today plus 13 days, rolling over month ends', () {
    final dates = form.selectableDates;
    expect(dates.length, 14);
    for (var i = 1; i < dates.length; i++) {
      expect(
        dates[i].difference(dates[i - 1]).inHours,
        inInclusiveRange(23, 25),
      );
    }
  });

  test('cannot select a slot that is already booked', () async {
    await form.selectDate(DateTime.now().add(const Duration(days: 1)));
    final taken = form.slots.where((s) => !s.isAvailable);
    if (taken.isNotEmpty) {
      form.selectSlot(taken.first);
      expect(form.selectedSlot, isNull);
    }
  });

  test('a successful booking is PENDING', () async {
    await form.selectDate(DateTime.now().add(const Duration(days: 2)));
    form.selectSlot(form.slots.firstWhere((s) => s.isAvailable));
    final booking = await form.submit(notes: '  Ring twice  ');
    expect(booking.status, BookingStatus.pending);
    expect(booking.notes, 'Ring twice');
  });

  test('409 slot taken: error, selection cleared, slots reloaded', () async {
    await form.selectDate(DateTime.now().add(const Duration(days: 3)));
    final slot = form.slots.firstWhere((s) => s.isAvailable);
    form.selectSlot(slot);

    graph.backend.loseNextBookingRace();
    await expectLater(form.submit(), throwsA(isA<ConflictException>()));

    expect(form.selectedSlot, isNull);
    final reloaded = form.slots.firstWhere(
      (s) => s.start.isAtSameMomentAs(slot.start),
    );
    expect(reloaded.isAvailable, isFalse);
  });

  test('push payload gives the deep link', () {
    final payload = PushPayload.fromJsonString(
      '{"type":"status_changed","booking_id":"b1000"}',
    );
    expect(payload.link.toString(), 'serveeasy://bookings/b1000');
    expect(
      PushPayload.fromJsonString(
        '{"link":"serveeasy://bookings/b7"}',
      ).link.toString(),
      'serveeasy://bookings/b7',
    );
  });
}
