import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:serveeasy_native/serveeasy_native.dart';

import '../logging/app_logger.dart';
import 'native_call.dart';

enum PushPermission { notDetermined, granted, denied }

/// Something that happened with notifications, from the native module.
sealed class PushEvent {
  const PushEvent();
}

/// New APNs device token; sent to POST /devices.
class PushTokenReceived extends PushEvent {
  const PushTokenReceived(this.token);

  final String token;
}

/// A notification arrived while the app was in the foreground.
class PushMessageReceived extends PushEvent {
  const PushMessageReceived(this.payload);

  final PushPayload payload;
}

/// The user tapped a notification.
class PushTapped extends PushEvent {
  const PushTapped(this.payload);

  final PushPayload payload;
}

/// Custom keys of our notifications, next to `aps`:
/// `{ "type": "booking_confirmed" | "status_changed", "booking_id": "...",
///    "status": "CONFIRMED", "link": "serveeasy://bookings/{id}" }`
class PushPayload {
  const PushPayload(this.data);

  factory PushPayload.fromJsonString(String? text) {
    if (text == null || text.isEmpty) return const PushPayload({});
    final decoded = jsonDecode(text);
    return PushPayload(
      decoded is Map<String, dynamic> ? decoded : const <String, dynamic>{},
    );
  }

  final Map<String, dynamic> data;

  String? get type => data['type'] as String?;
  String? get bookingId => data['booking_id'] as String?;

  /// The deep link to open on tap. Falls back to building it from the id.
  Uri? get link {
    final link = data['link'] as String?;
    if (link != null) return Uri.tryParse(link);
    final id = bookingId;
    return id == null ? null : Uri.parse('serveeasy://bookings/$id');
  }
}

abstract interface class PushService {
  Future<PushPermission> permissionStatus();

  /// Shows the system prompt (only possible once per install).
  Future<PushPermission> requestPermission();

  Stream<PushEvent> get events;
}

/// APNs through the native Swift module.
class NativePushService implements PushService {
  NativePushService({MethodChannel? methods, EventChannel? events})
    : _methods = methods ?? const MethodChannel(NativeChannels.push),
      _events = events ?? const EventChannel(NativeChannels.appEvents);

  static const _log = AppLogger('Push');

  final MethodChannel _methods;
  final EventChannel _events;

  @override
  Future<PushPermission> permissionStatus() => guardNative(() async {
    final status = await _methods.invokeMethod<String>('getPermissionStatus');
    return _parse(status);
  });

  @override
  Future<PushPermission> requestPermission() => guardNative(() async {
    final status = await _methods.invokeMethod<String>('requestPermission');
    return _parse(status);
  });

  @override
  late final Stream<PushEvent> events = _events
      .receiveBroadcastStream()
      .map((raw) => _decode(raw as Map<Object?, Object?>))
      .where((event) => event != null)
      .cast<PushEvent>();

  PushEvent? _decode(Map<Object?, Object?> raw) {
    switch (raw['type']) {
      case 'token':
        return PushTokenReceived(raw['token']! as String);
      case 'message':
        return PushMessageReceived(
          PushPayload.fromJsonString(raw['payload'] as String?),
        );
      case 'tap':
        return PushTapped(
          PushPayload.fromJsonString(raw['payload'] as String?),
        );
      case 'tokenError':
        // Expected on the Simulator without a paid account; simctl push
        // still delivers notifications.
        _log.info('APNs registration failed: ${raw['message']}');
        return null;
      default:
        return null;
    }
  }

  static PushPermission _parse(String? status) => switch (status) {
    'authorized' || 'provisional' || 'granted' => PushPermission.granted,
    'notDetermined' => PushPermission.notDetermined,
    _ => PushPermission.denied,
  };
}

/// Android preview and tests: no notifications.
class NoopPushService implements PushService {
  const NoopPushService();

  @override
  Future<PushPermission> permissionStatus() async => PushPermission.denied;

  @override
  Future<PushPermission> requestPermission() async => PushPermission.denied;

  @override
  Stream<PushEvent> get events => const Stream.empty();
}
