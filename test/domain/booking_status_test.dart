import 'package:flutter_test/flutter_test.dart';
import 'package:serveeasy/domain/booking_status.dart';

void main() {
  group('BookingStatus transitions', () {
    test('customer can cancel only PENDING and CONFIRMED', () {
      final cancellable = BookingStatus.values
          .where((s) => s.canBeCancelledByCustomer)
          .toSet();
      expect(cancellable, {BookingStatus.pending, BookingStatus.confirmed});
    });

    test('happy path is allowed step by step', () {
      expect(
        BookingStatus.pending.canTransitionTo(BookingStatus.confirmed),
        isTrue,
      );
      expect(
        BookingStatus.confirmed.canTransitionTo(BookingStatus.inProgress),
        isTrue,
      );
      expect(
        BookingStatus.inProgress.canTransitionTo(BookingStatus.completed),
        isTrue,
      );
    });

    test('invalid jumps are rejected', () {
      expect(
        BookingStatus.pending.canTransitionTo(BookingStatus.completed),
        isFalse,
      );
      expect(
        BookingStatus.inProgress.canTransitionTo(BookingStatus.cancelled),
        isFalse,
      );
      expect(
        BookingStatus.completed.canTransitionTo(BookingStatus.cancelled),
        isFalse,
      );
    });

    test('COMPLETED and CANCELLED are terminal', () {
      expect(BookingStatus.completed.isTerminal, isTrue);
      expect(BookingStatus.cancelled.isTerminal, isTrue);
      expect(BookingStatus.pending.isTerminal, isFalse);
    });
  });

  group('wire format', () {
    test('round-trips every status', () {
      for (final s in BookingStatus.values) {
        expect(BookingStatus.fromWire(s.wireName), s);
      }
    });

    test('unknown value throws FormatException', () {
      expect(() => BookingStatus.fromWire('LOST'), throwsFormatException);
    });
  });

  test('tabs group statuses', () {
    expect(BookingTab.upcoming.statuses, [
      BookingStatus.pending,
      BookingStatus.confirmed,
      BookingStatus.inProgress,
    ]);
    expect(BookingTab.completed.statuses, [BookingStatus.completed]);
    expect(BookingTab.cancelled.statuses, [BookingStatus.cancelled]);
  });
}
