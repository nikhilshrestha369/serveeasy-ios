import 'dart:convert';

import 'package:hive_ce/hive_ce.dart';

import '../models/booking.dart';
import '../models/service.dart';
import '../models/user.dart';

/// Offline cache on top of Hive.
///
/// Values are stored as JSON strings in `Box<String>`, reusing each model's
/// own `toJson` / `fromJson`. That avoids Hive type adapters and code
/// generation, and the cache format is exactly the API format.
///
/// Boxes:
/// - `services`: `s:<id>` -> one service, `q:<query key>` -> ids of a list
/// - `bookings`: `<id>` -> one booking (tabs are filtered by status locally,
///   so a status change moves the booking between tabs automatically)
/// - `session`: the signed-in user and token expiry. The token itself lives
///   only in the Keychain.
class CacheStore {
  CacheStore._(this._services, this._bookings, this._session);

  /// Call `Hive.init(path)` before this.
  static Future<CacheStore> open() async => CacheStore._(
    await Hive.openBox<String>('services'),
    await Hive.openBox<String>('bookings'),
    await Hive.openBox<String>('session'),
  );

  final Box<String> _services;
  final Box<String> _bookings;
  final Box<String> _session;

  // --- services --------------------------------------------------------------

  /// Saves one page of a list. Page 1 replaces what was saved for [queryKey];
  /// later pages are appended, so offline the user sees everything they had
  /// scrolled through.
  Future<void> saveServiceList(
    String queryKey,
    List<ServiceItem> items, {
    required bool append,
  }) async {
    final ids = append ? _readIds(queryKey) : <String>[];
    for (final item in items) {
      if (!ids.contains(item.id)) ids.add(item.id);
    }
    await _services.putAll({
      for (final item in items) 's:${item.id}': jsonEncode(item.toJson()),
      'q:$queryKey': jsonEncode(ids),
    });
  }

  List<ServiceItem>? readServiceList(String queryKey) {
    if (!_services.containsKey('q:$queryKey')) return null;
    return _readIds(queryKey).map(readService).nonNulls.toList();
  }

  Future<void> saveService(ServiceItem item) =>
      _services.put('s:${item.id}', jsonEncode(item.toJson()));

  ServiceItem? readService(String id) {
    final raw = _services.get('s:$id');
    return raw == null
        ? null
        : ServiceItem.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  List<String> _readIds(String queryKey) {
    final raw = _services.get('q:$queryKey');
    return raw == null
        ? <String>[]
        : (jsonDecode(raw) as List<dynamic>).cast<String>().toList();
  }

  // --- bookings --------------------------------------------------------------

  Future<void> saveBookings(Iterable<Booking> bookings) => _bookings.putAll({
    for (final b in bookings) b.id: jsonEncode(b.toJson()),
  });

  Booking? readBooking(String id) {
    final raw = _bookings.get(id);
    return raw == null ? null : _decodeBooking(raw);
  }

  List<Booking> readAllBookings() =>
      _bookings.values.map(_decodeBooking).toList();

  Booking _decodeBooking(String raw) =>
      Booking.fromJson(jsonDecode(raw) as Map<String, dynamic>);

  // --- session ---------------------------------------------------------------

  Future<void> saveSession(User user, DateTime expiresAt) => _session.put(
    'current',
    jsonEncode({
      'user': user.toJson(),
      'expires_at': expiresAt.toUtc().toIso8601String(),
    }),
  );

  ({User user, DateTime expiresAt})? readSession() {
    final raw = _session.get('current');
    if (raw == null) return null;
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return (
      user: User.fromJson(json['user'] as Map<String, dynamic>),
      expiresAt: DateTime.parse(json['expires_at'] as String),
    );
  }

  /// Logout: remove every cached record.
  Future<void> clear() async {
    await _services.clear();
    await _bookings.clear();
    await _session.clear();
  }
}
