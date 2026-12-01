import 'dart:async';

import '../../core/connectivity/connectivity_service.dart';
import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../domain/booking_status.dart';
import '../local/cache_store.dart';
import '../models/booking.dart';
import '../remote/booking_socket.dart';
import '../remote/bookings_api.dart';

class BookingsPage {
  const BookingsPage({
    required this.items,
    required this.page,
    required this.hasMore,
    required this.fromCache,
  });

  final List<Booking> items;
  final int page;
  final bool hasMore;
  final bool fromCache;
}

/// Bookings from the API, the Hive cache and the live socket, merged into one
/// stream of changes ([updates]).
///
/// Every change, whether it came from our own create/cancel or from the
/// socket, is written to the cache and then emitted on [updates]. The list
/// and detail screens both listen to it, so they cannot drift apart.
class BookingRepository {
  BookingRepository({
    required BookingsApi api,
    required CacheStore cache,
    required ConnectivityService connectivity,
    required BookingSocketClient socket,
  }) : _api = api,
       _cache = cache,
       _connectivity = connectivity,
       _socket = socket {
    _eventSubscription = socket.events.listen(
      (event) => unawaited(applyStatusEvent(event)),
    );
    _connectivitySubscription = connectivity.changes.listen((online) {
      // No point retrying the socket while offline; reconnect when back.
      online ? socket.resume() : socket.pause();
    });
  }

  static const _log = AppLogger('BookingRepository');

  final BookingsApi _api;
  final CacheStore _cache;
  final ConnectivityService _connectivity;
  final BookingSocketClient _socket;
  final _updates = StreamController<Booking>.broadcast();
  late final StreamSubscription<BookingStatusEvent> _eventSubscription;
  late final StreamSubscription<bool> _connectivitySubscription;

  /// Every booking that changed, after it has been saved to the cache.
  Stream<Booking> get updates => _updates.stream;

  /// Fires after the socket reconnects; listeners should refetch because
  /// events may have been missed.
  Stream<void> get resyncNeeded => _socket.onReconnected;

  Stream<SocketStatus> get liveStatusChanges => _socket.statusChanges;
  SocketStatus get liveStatus => _socket.status;

  void startLiveUpdates(String token) => _socket.start(token);
  void stopLiveUpdates() => _socket.stop();

  // --- reads -----------------------------------------------------------------

  Future<BookingsPage> fetchTab(BookingTab tab, {int page = 1}) async {
    if (_connectivity.isOnline) {
      try {
        final result = await _api.mine(statuses: tab.statuses, page: page);
        await _cache.saveBookings(result.items);
        return BookingsPage(
          items: result.items,
          page: page,
          hasMore: result.hasMore,
          fromCache: false,
        );
      } on NetworkException {
        // Fall through to the cache.
      }
    }
    if (page > 1) throw const OfflineException();
    final cached =
        _cache.readAllBookings().where((b) => b.status.tab == tab).toList()
          ..sort(compareForTab(tab));
    return BookingsPage(
      items: cached,
      page: 1,
      hasMore: false,
      fromCache: true,
    );
  }

  Future<Booking> getBooking(String id) async {
    if (_connectivity.isOnline) {
      try {
        final booking = await _api.get(id);
        await _cache.saveBookings([booking]);
        return booking;
      } on NetworkException {
        // Fall through to the cache.
      }
    }
    final cached = _cache.readBooking(id);
    if (cached == null) throw const OfflineException();
    return cached;
  }

  /// Fetches one booking and publishes it, so open screens update. Used when
  /// a push notification says a booking changed.
  Future<void> refreshBooking(String id) async {
    if (!_connectivity.isOnline) return;
    try {
      await _publish(await _api.get(id));
    } on AppException catch (e) {
      _log.warning('could not refresh $id', e);
    }
  }

  /// Upcoming bookings: soonest first. Past ones: most recent first.
  static Comparator<Booking> compareForTab(BookingTab tab) =>
      tab == BookingTab.upcoming
      ? (a, b) => a.slotStart.compareTo(b.slotStart)
      : (a, b) => b.slotStart.compareTo(a.slotStart);

  // --- writes ----------------------------------------------------------------

  Future<Booking> create({
    required String serviceId,
    required DateTime slotStart,
    String? notes,
  }) async {
    _requireOnline();
    final booking = await _api.create(
      serviceId: serviceId,
      slotStart: slotStart,
      notes: notes,
    );
    await _publish(booking);
    return booking;
  }

  Future<Booking> cancel(Booking booking) async {
    // The UI hides the button in this case; this guard keeps the rule true
    // even if a stale screen calls it.
    if (!booking.canCancel) {
      throw ConflictException(
        'A ${booking.status.label.toLowerCase()} booking cannot be cancelled.',
        code: 'INVALID_STATUS_TRANSITION',
      );
    }
    _requireOnline();
    final updated = await _api.cancel(booking.id);
    await _publish(updated);
    return updated;
  }

  void _requireOnline() {
    if (!_connectivity.isOnline) throw const OfflineException();
  }

  // --- live updates ----------------------------------------------------------

  /// Applies one WebSocket event:
  /// 1. Older than or equal to what we have -> ignore (duplicate or
  ///    out-of-order delivery).
  /// 2. A legal next step from the cached status -> apply locally.
  /// 3. Anything else (unknown booking, or we missed intermediate events
  ///    while disconnected) -> fetch the booking from the server, which is
  ///    the source of truth.
  Future<void> applyStatusEvent(BookingStatusEvent event) async {
    final cached = _cache.readBooking(event.bookingId);
    if (cached != null && !event.updatedAt.isAfter(cached.updatedAt)) {
      _log.debug('ignored stale event for ${event.bookingId}');
      return;
    }
    try {
      final updated =
          (cached != null && cached.status.canTransitionTo(event.status))
          ? cached.withStatus(event.status, event.updatedAt)
          : await _api.get(event.bookingId);
      await _publish(updated);
    } on AppException catch (e) {
      _log.warning('could not apply event for ${event.bookingId}', e);
    }
  }

  Future<void> _publish(Booking booking) async {
    await _cache.saveBookings([booking]);
    _updates.add(booking);
  }

  void dispose() {
    unawaited(_eventSubscription.cancel());
    unawaited(_connectivitySubscription.cancel());
    unawaited(_updates.close());
  }
}
