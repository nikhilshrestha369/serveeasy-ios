import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../../core/logging/app_logger.dart';
import '../../domain/booking_status.dart';
import '../models/booking.dart';
import 'mock_seed.dart';

/// A request as the mock backend sees it (already stripped of the base URL).
class MockRequest {
  const MockRequest({
    required this.method,
    required this.path,
    this.query = const {},
    this.body,
    this.headers = const {},
  });

  final String method;
  final String path;
  final Map<String, String> query;
  final Map<String, dynamic>? body;
  final Map<String, String> headers;
}

class MockResponse {
  const MockResponse(this.statusCode, [this.body]);

  /// Error body shape shared by every endpoint:
  /// `{ "error": { "code": "...", "message": "...", "fields": {...} } }`
  factory MockResponse.error(
    int statusCode,
    String code,
    String message, {
    Map<String, String>? fields,
  }) => MockResponse(statusCode, {
    'error': {
      'code': code,
      'message': message,
      if (fields != null && fields.isNotEmpty) 'fields': fields,
    },
  });

  final int statusCode;
  final Object? body;
}

class _MockUser {
  _MockUser(this.id, this.name, this.email, this.password);

  final String id;
  final String name;
  final String email;
  final String password;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'email': email};
}

class _TokenInfo {
  _TokenInfo(this.userId, this.expiresAt);

  final String userId;
  DateTime expiresAt;
}

/// In-memory fake of the ServeEasy backend. It implements the REST contract
/// and a WebSocket-like event stream, and exposes debug controls so error
/// paths (401, 409, 500, socket drops) can be shown on demand.
///
/// State lives only in memory: restarting the app resets it.
class MockBackend {
  MockBackend({
    DateTime Function()? clock,
    this.autoConfirmDelay = const Duration(seconds: 8),
    this.tokenLifetime = const Duration(hours: 1),
  }) : _now = clock ?? DateTime.now {
    _seed();
  }

  static const demoEmail = 'demo@serveeasy.app';
  static const demoPassword = 'Password123';

  static const _log = AppLogger('MockBackend');
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final DateTime Function() _now;

  /// After a booking is created, an "admin" confirms it after this delay.
  /// Null turns auto-confirm off (used by tests).
  final Duration? autoConfirmDelay;
  final Duration tokenLifetime;

  final _users = <String, _MockUser>{}; // by email
  final _tokens = <String, _TokenInfo>{};
  final _services = <Map<String, dynamic>>[];
  final _bookings = <String, Booking>{};
  final _bookingOwner = <String, String>{}; // bookingId -> userId
  final _slotsTakenByOthers = <String>{}; // "serviceId|isoStart"
  final _deviceTokens = <String, String>{}; // userId -> push token
  final _sockets = <StreamController<String>>{};
  final _timers = <Timer>[];

  int _idCounter = 1000;
  int? _forcedErrorStatus;
  bool _nextBookingLosesRace = false;

  // ---------------------------------------------------------------------------
  // Debug controls (used by the in-app "Mock controls" panel and tests)
  // ---------------------------------------------------------------------------

  /// The next REST call fails with [statusCode] (for example 500).
  void forceNextError(int statusCode) => _forcedErrorStatus = statusCode;

  /// Every issued token becomes expired, so the next call returns 401.
  void expireAllTokens() {
    for (final info in _tokens.values) {
      info.expiresAt = _now().subtract(const Duration(seconds: 1));
    }
  }

  /// Simulates another customer taking the slot just before our request,
  /// so the next POST /bookings returns 409.
  void loseNextBookingRace() => _nextBookingLosesRace = true;

  /// Admin action: moves a booking to its next "happy path" status and
  /// pushes the change on the socket. Returns the new status, or null if the
  /// booking is already final.
  BookingStatus? advanceBookingStatus(String bookingId) {
    final booking = _bookings[bookingId];
    if (booking == null) return null;
    final next = switch (booking.status) {
      BookingStatus.pending => BookingStatus.confirmed,
      BookingStatus.confirmed => BookingStatus.inProgress,
      BookingStatus.inProgress => BookingStatus.completed,
      _ => null,
    };
    if (next == null) return null;
    _changeStatus(booking, next);
    return next;
  }

  /// Closes every open socket with an error, like a network drop.
  void dropSocketConnections() {
    for (final socket in _sockets.toList()) {
      socket.addError(const SocketDropped());
      unawaited(socket.close());
    }
    _sockets.clear();
  }

  /// Ids of the bookings of a user, newest first (for the debug panel).
  List<Booking> bookingsOf(String email) {
    final user = _users[email];
    if (user == null) return const [];
    return _bookings.values
        .where((b) => _bookingOwner[b.id] == user.id)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  String? deviceTokenOf(String email) => _deviceTokens[_users[email]?.id];

  // ---------------------------------------------------------------------------
  // WebSocket
  // ---------------------------------------------------------------------------

  /// Opens a fake socket for [token]. Each event is the JSON text a real
  /// server would send on WS /ws/bookings.
  Stream<String> openSocket(String token) {
    final info = _tokens[token];
    if (info == null || !_now().isBefore(info.expiresAt)) {
      return Stream.error(const SocketDropped('Unauthorized'));
    }
    late final StreamController<String> controller;
    controller = StreamController<String>(
      onCancel: () => _sockets.remove(controller),
    );
    _sockets.add(controller);
    _log.debug('socket opened (${_sockets.length} open)');
    return controller.stream;
  }

  void _emit(BookingStatusEvent event) {
    final text = jsonEncode(event.toJson());
    for (final socket in _sockets) {
      socket.add(text);
    }
  }

  // ---------------------------------------------------------------------------
  // REST
  // ---------------------------------------------------------------------------

  Future<MockResponse> handle(MockRequest request) async {
    final forced = _forcedErrorStatus;
    if (forced != null) {
      _forcedErrorStatus = null;
      return MockResponse.error(
        forced,
        forced >= 500 ? 'INTERNAL_ERROR' : 'FORCED_ERROR',
        'Simulated $forced error.',
      );
    }

    final method = request.method.toUpperCase();
    final segments = request.path
        .split('/')
        .where((s) => s.isNotEmpty)
        .toList();

    try {
      // Public routes.
      if (method == 'POST' && _is(segments, ['auth', 'register'])) {
        return _register(request.body ?? const {});
      }
      if (method == 'POST' && _is(segments, ['auth', 'login'])) {
        return _login(request.body ?? const {});
      }

      // Everything else needs a valid bearer token.
      final auth = _authenticate(request.headers);
      if (auth is MockResponse) return auth;
      final user = auth as _MockUser;

      return switch ((method, segments)) {
        ('GET', ['services']) => _listServices(request.query),
        ('GET', ['services', final id]) => _getService(id),
        ('GET', ['services', final id, 'slots']) => _getSlots(
          id,
          request.query['date'],
        ),
        ('POST', ['bookings']) => _createBooking(
          user,
          request.body ?? const {},
        ),
        ('GET', ['bookings', 'me']) => _myBookings(user, request.query),
        ('GET', ['bookings', final id]) => _getBooking(user, id),
        ('POST', ['bookings', final id, 'cancel']) => _cancelBooking(user, id),
        ('POST', ['devices']) => _registerDevice(
          user,
          request.body ?? const {},
        ),
        _ => MockResponse.error(
          404,
          'NOT_FOUND',
          'No route for $method ${request.path}',
        ),
      };
    } on FormatException catch (e) {
      return MockResponse.error(400, 'VALIDATION_ERROR', e.message);
    }
  }

  bool _is(List<String> segments, List<String> expected) =>
      segments.length == expected.length &&
      Iterable<int>.generate(
        segments.length,
      ).every((i) => segments[i] == expected[i]);

  Object _authenticate(Map<String, String> headers) {
    final header = headers['authorization'] ?? headers['Authorization'];
    if (header == null || !header.startsWith('Bearer ')) {
      return MockResponse.error(401, 'UNAUTHORIZED', 'Missing access token.');
    }
    final info = _tokens[header.substring(7)];
    if (info == null) {
      return MockResponse.error(401, 'UNAUTHORIZED', 'Invalid access token.');
    }
    if (!_now().isBefore(info.expiresAt)) {
      return MockResponse.error(401, 'TOKEN_EXPIRED', 'Access token expired.');
    }
    return _users.values.firstWhere((u) => u.id == info.userId);
  }

  // --- auth ------------------------------------------------------------------

  Map<String, String> _validateCredentials(Map<String, dynamic> body) {
    final email = (body['email'] as String? ?? '').trim();
    final password = body['password'] as String? ?? '';
    return {
      if (!_emailPattern.hasMatch(email)) 'email': 'Enter a valid email.',
      if (password.length < 8) 'password': 'Use at least 8 characters.',
    };
  }

  MockResponse _register(Map<String, dynamic> body) {
    final name = (body['name'] as String? ?? '').trim();
    final fields = {
      if (name.isEmpty) 'name': 'Name is required.',
      ..._validateCredentials(body),
    };
    if (fields.isNotEmpty) {
      return MockResponse.error(
        400,
        'VALIDATION_ERROR',
        'Check the highlighted fields.',
        fields: fields,
      );
    }
    final email = (body['email'] as String).trim().toLowerCase();
    if (_users.containsKey(email)) {
      return MockResponse.error(
        409,
        'EMAIL_TAKEN',
        'An account with this email already exists.',
      );
    }
    final user = _MockUser(
      'u${_nextId()}',
      name,
      email,
      body['password'] as String,
    );
    _users[email] = user;
    return MockResponse(201, _issueToken(user));
  }

  MockResponse _login(Map<String, dynamic> body) {
    final fields = _validateCredentials(body);
    if (fields.isNotEmpty) {
      return MockResponse.error(
        400,
        'VALIDATION_ERROR',
        'Check the highlighted fields.',
        fields: fields,
      );
    }
    final user = _users[(body['email'] as String).trim().toLowerCase()];
    if (user == null || user.password != body['password']) {
      return MockResponse.error(
        401,
        'INVALID_CREDENTIALS',
        'Email or password is incorrect.',
      );
    }
    return MockResponse(200, _issueToken(user));
  }

  Map<String, dynamic> _issueToken(_MockUser user) {
    // JWT-shaped but not signed: header.payload.signature.
    final payload = base64Url.encode(
      utf8.encode(jsonEncode({'sub': user.id, 'jti': _nextId()})),
    );
    final token = 'eyJhbGciOiJub25lIn0.$payload.mock-signature';
    _tokens[token] = _TokenInfo(user.id, _now().add(tokenLifetime));
    return {
      'access_token': token,
      'expires_in': tokenLifetime.inSeconds,
      'user': user.toJson(),
    };
  }

  // --- services --------------------------------------------------------------

  MockResponse _listServices(Map<String, String> query) {
    final page = max(1, int.tryParse(query['page'] ?? '') ?? 1);
    final size = (int.tryParse(query['size'] ?? '') ?? 20).clamp(1, 50);
    final q = query['q']?.trim().toLowerCase() ?? '';
    final category = query['category'];
    final minPrice = double.tryParse(query['min_price'] ?? '');
    final maxPrice = double.tryParse(query['max_price'] ?? '');
    final lat = double.tryParse(query['lat'] ?? '');
    final lng = double.tryParse(query['lng'] ?? '');

    var items = _services
        .where((s) {
          final price = s['price'] as double;
          return (q.isEmpty ||
                  (s['name'] as String).toLowerCase().contains(q)) &&
              (category == null ||
                  category.isEmpty ||
                  s['category'] == category) &&
              (minPrice == null || price >= minPrice) &&
              (maxPrice == null || price <= maxPrice);
        })
        .map((s) => Map<String, dynamic>.of(s))
        .toList();

    if (lat != null && lng != null) {
      for (final s in items) {
        final p = s['provider'] as Map<String, dynamic>;
        s['distance_km'] = double.parse(
          haversineKm(
            lat,
            lng,
            p['lat'] as double,
            p['lng'] as double,
          ).toStringAsFixed(2),
        );
      }
      items.sort(
        (a, b) =>
            (a['distance_km'] as double).compareTo(b['distance_km'] as double),
      );
    }

    final total = items.length;
    items = items.skip((page - 1) * size).take(size).toList();
    return MockResponse(200, {
      'items': items,
      'page': page,
      'size': size,
      'total': total,
    });
  }

  Map<String, dynamic>? _findService(String id) {
    for (final s in _services) {
      if (s['id'] == id) return s;
    }
    return null;
  }

  MockResponse _getService(String id) {
    final service = _findService(id);
    if (service == null) {
      return MockResponse.error(404, 'NOT_FOUND', 'Service not found.');
    }
    return MockResponse(200, service);
  }

  /// Hourly slots from 09:00 to 17:00 (local time) for [dateText].
  List<Map<String, dynamic>> _slotsFor(String serviceId, DateTime day) {
    final now = _now();
    return [
      for (var hour = 9; hour < 17; hour++)
        () {
          final start = DateTime(day.year, day.month, day.day, hour);
          final end = start.add(const Duration(hours: 1));
          final key = _slotKey(serviceId, start);
          // Deterministic "already booked by other customers" pattern.
          final bookedByOthers =
              (serviceId.hashCode + day.day * 7 + hour * 13) % 5 == 0;
          final available =
              start.isAfter(now) &&
              !bookedByOthers &&
              !_slotsTakenByOthers.contains(key) &&
              !_isSlotBookedByAnyone(serviceId, start);
          return {
            'start': start.toUtc().toIso8601String(),
            'end': end.toUtc().toIso8601String(),
            'available': available,
          };
        }(),
    ];
  }

  MockResponse _getSlots(String serviceId, String? dateText) {
    final service = _findService(serviceId);
    if (service == null) {
      return MockResponse.error(404, 'NOT_FOUND', 'Service not found.');
    }
    final day = dateText == null ? null : DateTime.tryParse(dateText);
    if (day == null) {
      return MockResponse.error(
        400,
        'VALIDATION_ERROR',
        'Query parameter "date" must be YYYY-MM-DD.',
        fields: {'date': 'Invalid date.'},
      );
    }
    if (service['is_active'] != true) {
      return const MockResponse(200, {'items': <Object>[]});
    }
    return MockResponse(200, {'items': _slotsFor(serviceId, day)});
  }

  // --- bookings --------------------------------------------------------------

  String _slotKey(String serviceId, DateTime start) =>
      '$serviceId|${start.toUtc().toIso8601String()}';

  bool _isSlotBookedByAnyone(String serviceId, DateTime start) =>
      _bookings.values.any(
        (b) =>
            b.serviceId == serviceId &&
            b.slotStart.isAtSameMomentAs(start) &&
            b.status != BookingStatus.cancelled,
      );

  MockResponse _createBooking(_MockUser user, Map<String, dynamic> body) {
    final serviceId = body['service_id'] as String?;
    final slotText = body['slot_start'] as String?;
    final notes = (body['notes'] as String?)?.trim();
    final slotStart = slotText == null ? null : DateTime.tryParse(slotText);
    final fields = {
      if (serviceId == null || serviceId.isEmpty) 'service_id': 'Required.',
      if (slotStart == null) 'slot_start': 'Pick a time slot.',
      if (notes != null && notes.length > 500)
        'notes': 'Keep notes under 500 characters.',
    };
    if (fields.isNotEmpty) {
      return MockResponse.error(
        400,
        'VALIDATION_ERROR',
        'Check the highlighted fields.',
        fields: fields,
      );
    }
    final service = _findService(serviceId!);
    if (service == null) {
      return MockResponse.error(404, 'NOT_FOUND', 'Service not found.');
    }
    if (service['is_active'] != true) {
      return MockResponse.error(
        400,
        'SERVICE_INACTIVE',
        'This service is not available right now.',
      );
    }

    final localStart = slotStart!.toLocal();
    final slot = _slotsFor(serviceId, localStart).where(
      (s) => DateTime.parse(s['start'] as String).isAtSameMomentAs(slotStart),
    );
    if (_nextBookingLosesRace && slot.isNotEmpty) {
      _nextBookingLosesRace = false;
      _slotsTakenByOthers.add(_slotKey(serviceId, slotStart));
      return MockResponse.error(
        409,
        'SLOT_TAKEN',
        'Someone just booked this slot. Please pick another time.',
      );
    }
    if (slot.isEmpty || slot.first['available'] != true) {
      return MockResponse.error(
        409,
        'SLOT_TAKEN',
        'This slot is no longer available. Please pick another time.',
      );
    }

    final now = _now();
    final provider = service['provider'] as Map<String, dynamic>;
    final booking = Booking(
      id: 'b${_nextId()}',
      serviceId: serviceId,
      serviceName: service['name'] as String,
      providerName: provider['name'] as String,
      slotStart: slotStart,
      slotEnd: slotStart.add(const Duration(hours: 1)),
      price: service['price'] as double,
      notes: (notes == null || notes.isEmpty) ? null : notes,
      status: BookingStatus.pending,
      createdAt: now,
      updatedAt: now,
      history: [StatusChange(status: BookingStatus.pending, at: now)],
    );
    _bookings[booking.id] = booking;
    _bookingOwner[booking.id] = user.id;

    final delay = autoConfirmDelay;
    if (delay != null) {
      _timers.add(
        Timer(delay, () {
          final current = _bookings[booking.id];
          if (current?.status == BookingStatus.pending) {
            _changeStatus(current!, BookingStatus.confirmed);
          }
        }),
      );
    }
    return MockResponse(201, booking.toJson());
  }

  MockResponse _myBookings(_MockUser user, Map<String, String> query) {
    final statuses = (query['status'] ?? '')
        .split(',')
        .where((s) => s.isNotEmpty)
        .map(BookingStatus.fromWire)
        .toSet();
    final page = max(1, int.tryParse(query['page'] ?? '') ?? 1);
    final size = (int.tryParse(query['size'] ?? '') ?? 20).clamp(1, 50);

    final mine = _bookings.values
        .where((b) => _bookingOwner[b.id] == user.id)
        .where((b) => statuses.isEmpty || statuses.contains(b.status))
        .toList();
    // Upcoming: soonest first. History: most recent first.
    final upcomingOnly =
        statuses.isNotEmpty && statuses.every((s) => !s.isTerminal);
    mine.sort(
      (a, b) => upcomingOnly
          ? a.slotStart.compareTo(b.slotStart)
          : b.slotStart.compareTo(a.slotStart),
    );
    return MockResponse(200, {
      'items': mine
          .skip((page - 1) * size)
          .take(size)
          .map((b) => b.toJson())
          .toList(),
      'page': page,
      'size': size,
      'total': mine.length,
    });
  }

  Booking? _ownedBooking(_MockUser user, String id) {
    final booking = _bookings[id];
    return (booking != null && _bookingOwner[id] == user.id) ? booking : null;
  }

  MockResponse _getBooking(_MockUser user, String id) {
    final booking = _ownedBooking(user, id);
    if (booking == null) {
      return MockResponse.error(404, 'NOT_FOUND', 'Booking not found.');
    }
    return MockResponse(200, booking.toJson());
  }

  MockResponse _cancelBooking(_MockUser user, String id) {
    final booking = _ownedBooking(user, id);
    if (booking == null) {
      return MockResponse.error(404, 'NOT_FOUND', 'Booking not found.');
    }
    if (!booking.status.canBeCancelledByCustomer) {
      return MockResponse.error(
        409,
        'INVALID_STATUS_TRANSITION',
        'A ${booking.status.label.toLowerCase()} booking cannot be cancelled.',
      );
    }
    return MockResponse(
      200,
      _changeStatus(booking, BookingStatus.cancelled).toJson(),
    );
  }

  MockResponse _registerDevice(_MockUser user, Map<String, dynamic> body) {
    final token = body['token'] as String?;
    if (token == null || token.isEmpty) {
      return MockResponse.error(
        400,
        'VALIDATION_ERROR',
        'Device token is required.',
        fields: {'token': 'Required.'},
      );
    }
    _deviceTokens[user.id] = token;
    return const MockResponse(201, {'registered': true});
  }

  Booking _changeStatus(Booking booking, BookingStatus next) {
    assert(booking.status.canTransitionTo(next), '${booking.status} -> $next');
    final updated = booking.withStatus(next, _now());
    _bookings[booking.id] = updated;
    _emit(
      BookingStatusEvent(
        bookingId: updated.id,
        status: updated.status,
        updatedAt: updated.updatedAt,
      ),
    );
    return updated;
  }

  // ---------------------------------------------------------------------------
  // Seed
  // ---------------------------------------------------------------------------

  int _nextId() => _idCounter++;

  void _seed() {
    final demo = _MockUser('u1', 'Demo Customer', demoEmail, demoPassword);
    _users[demo.email] = demo;

    for (var i = 0; i < seedServices.length; i++) {
      final s = seedServices[i];
      final provider = seedProviders[i % seedProviders.length];
      _services.add({
        'id': 's${i + 1}',
        'name': s.name,
        'description': s.description,
        'category': s.category,
        'price': s.price,
        'duration_minutes': s.durationMinutes,
        'is_active': s.isActive,
        'image_url': 'https://picsum.photos/seed/serveeasy-s${i + 1}/600/400',
        'rating': 3.8 + (i % 12) / 10,
        'provider': provider.toJson(),
      });
    }

    // A few past and future bookings so every tab has content on first run.
    final now = _now();
    DateTime at(int days, int hour) =>
        DateTime(now.year, now.month, now.day + days, hour);
    void add(int serviceIndex, DateTime start, List<BookingStatus> path) {
      final service = _services[serviceIndex];
      // Created 3 days before the slot, but never in the future: a future
      // timestamp would make every live update look stale.
      var created = start.subtract(const Duration(days: 3));
      if (created.isAfter(now)) {
        created = now.subtract(const Duration(days: 1));
      }
      var booking = Booking(
        id: 'b${_nextId()}',
        serviceId: service['id'] as String,
        serviceName: service['name'] as String,
        providerName:
            (service['provider'] as Map<String, dynamic>)['name'] as String,
        slotStart: start,
        slotEnd: start.add(const Duration(hours: 1)),
        price: service['price'] as double,
        status: BookingStatus.pending,
        createdAt: created,
        updatedAt: created,
        history: [StatusChange(status: BookingStatus.pending, at: created)],
      );
      var t = created;
      for (final status in path) {
        t = t.add(const Duration(hours: 5));
        booking = booking.withStatus(status, t.isAfter(now) ? now : t);
      }
      _bookings[booking.id] = booking;
      _bookingOwner[booking.id] = demo.id;
    }

    add(0, at(2, 10), const [BookingStatus.confirmed]);
    add(4, at(4, 14), const []);
    add(14, at(-6, 11), const [
      BookingStatus.confirmed,
      BookingStatus.inProgress,
      BookingStatus.completed,
    ]);
    add(11, at(-12, 15), const [
      BookingStatus.confirmed,
      BookingStatus.inProgress,
      BookingStatus.completed,
    ]);
    add(9, at(-3, 9), const [BookingStatus.cancelled]);
  }

  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    for (final socket in _sockets) {
      unawaited(socket.close());
    }
    _sockets.clear();
  }
}

/// Error added to a fake socket when the connection drops.
class SocketDropped implements Exception {
  const SocketDropped([this.reason = 'Connection lost']);

  final String reason;

  @override
  String toString() => 'SocketDropped: $reason';
}

/// Great-circle distance in kilometres.
double haversineKm(double lat1, double lng1, double lat2, double lng2) {
  const earthRadiusKm = 6371.0;
  double rad(double deg) => deg * pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a =
      sin(dLat / 2) * sin(dLat / 2) +
      cos(rad(lat1)) * cos(rad(lat2)) * sin(dLng / 2) * sin(dLng / 2);
  return earthRadiusKm * 2 * atan2(sqrt(a), sqrt(1 - a));
}
