import 'package:flutter_test/flutter_test.dart';
import 'package:serveeasy/data/models/booking.dart';
import 'package:serveeasy/data/models/page_result.dart';
import 'package:serveeasy/data/models/service.dart';
import 'package:serveeasy/data/models/user.dart';
import 'package:serveeasy/domain/booking_status.dart';

void main() {
  final serviceJson = <String, dynamic>{
    'id': 's1',
    'name': 'Deep Home Cleaning',
    'description': 'Full clean',
    'category': 'Cleaning',
    'price': 4500,
    'duration_minutes': 240,
    'is_active': true,
    'image_url': null,
    'rating': 4.5,
    'provider': {
      'id': 'p1',
      'name': 'Sparkle',
      'address': 'Thamel',
      'lat': 27.7,
      'lng': 85.3,
    },
    'distance_km': 1.25,
  };

  final bookingJson = <String, dynamic>{
    'id': 'b1',
    'service_id': 's1',
    'service_name': 'Deep Home Cleaning',
    'provider_name': 'Sparkle',
    'slot_start': '2026-12-05T04:15:00.000Z',
    'slot_end': '2026-12-05T05:15:00.000Z',
    'price': 4500.0,
    'notes': 'Ring the bell',
    'status': 'CONFIRMED',
    'created_at': '2026-12-01T10:00:00.000Z',
    'updated_at': '2026-12-01T11:00:00.000Z',
    'history': [
      {'status': 'PENDING', 'at': '2026-12-01T10:00:00.000Z'},
      {'status': 'CONFIRMED', 'at': '2026-12-01T11:00:00.000Z'},
    ],
  };

  test('ServiceItem parses ints as doubles and nested provider', () {
    final s = ServiceItem.fromJson(serviceJson);
    expect(s.price, 4500.0);
    expect(s.provider.latitude, 27.7);
    expect(s.distanceKm, 1.25);
    expect(s.imageUrl, isNull);
  });

  test('ServiceItem toJson -> fromJson round-trips (used by the cache)', () {
    final s = ServiceItem.fromJson(serviceJson);
    final again = ServiceItem.fromJson(s.toJson());
    expect(again.id, s.id);
    expect(again.provider.name, s.provider.name);
    expect(again.distanceKm, s.distanceKm);
  });

  test('Booking parses status and history', () {
    final b = Booking.fromJson(bookingJson);
    expect(b.status, BookingStatus.confirmed);
    expect(b.history.map((h) => h.status), [
      BookingStatus.pending,
      BookingStatus.confirmed,
    ]);
    expect(b.slotStart.isUtc, isTrue);
    expect(b.canCancel, isTrue);
  });

  test('Booking.withStatus appends to the timeline', () {
    final b = Booking.fromJson(bookingJson);
    final at = DateTime.utc(2026, 12, 2);
    final next = b.withStatus(BookingStatus.inProgress, at);
    expect(next.status, BookingStatus.inProgress);
    expect(next.updatedAt, at);
    expect(next.history.length, 3);
    expect(next.canCancel, isFalse);
    expect(b.history.length, 2, reason: 'original is not mutated');
  });

  test('Booking with an unknown status fails loudly', () {
    expect(
      () => Booking.fromJson({...bookingJson, 'status': 'ARCHIVED'}),
      throwsFormatException,
    );
  });

  test('BookingStatusEvent parses the WebSocket payload', () {
    final e = BookingStatusEvent.fromJson({
      'booking_id': 'b1',
      'status': 'IN_PROGRESS',
      'updated_at': '2026-12-01T12:00:00Z',
    });
    expect(e.bookingId, 'b1');
    expect(e.status, BookingStatus.inProgress);
  });

  test('AuthSession computes expiry from expires_in', () {
    final now = DateTime(2026, 12, 1, 10);
    final session = AuthSession.fromLoginJson({
      'access_token': 'abc',
      'expires_in': 3600,
      'user': {'id': 'u1', 'name': 'Demo', 'email': 'demo@x.com'},
    }, now: now);
    expect(session.expiresAt, DateTime(2026, 12, 1, 11));
    expect(session.isExpired(DateTime(2026, 12, 1, 10, 59)), isFalse);
    expect(session.isExpired(DateTime(2026, 12, 1, 11)), isTrue);
  });

  test('PageResult.hasMore', () {
    PageResult<int> page(int p, int total) =>
        PageResult(items: const [], page: p, size: 10, total: total);
    expect(page(1, 25).hasMore, isTrue);
    expect(page(3, 25).hasMore, isFalse);
    expect(page(2, 20).hasMore, isFalse);
  });
}
