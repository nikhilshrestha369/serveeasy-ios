import 'dart:async';

import 'package:flutter/material.dart';

import '../core/errors/app_exception.dart';
import '../core/logging/app_logger.dart';
import '../core/native/push_service.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/booking_repository.dart';
import 'deep_links.dart';

/// Connects push notifications to the rest of the app:
/// - device token -> POST /devices (again after every login)
/// - notification while the app is open -> refresh that booking
/// - notification tap -> open its deep link (serveeasy://bookings/{id})
/// - permission is asked right after the first booking, with a short
///   explanation first, because the system prompt can only be shown once.
class PushCoordinator {
  PushCoordinator({
    required PushService push,
    required AuthRepository auth,
    required BookingRepository bookings,
    required DeepLinkController deepLinks,
    required bool Function() isSignedIn,
  }) : _push = push,
       _auth = auth,
       _bookings = bookings,
       _deepLinks = deepLinks,
       _isSignedIn = isSignedIn;

  static const _log = AppLogger('PushCoordinator');

  final PushService _push;
  final AuthRepository _auth;
  final BookingRepository _bookings;
  final DeepLinkController _deepLinks;
  final bool Function() _isSignedIn;

  StreamSubscription<PushEvent>? _subscription;
  String? _token;
  bool _askedThisSession = false;

  void start() {
    _subscription = _push.events.listen(
      _onEvent,
      onError: (Object e) => _log.warning('push event error', e),
    );
    // If permission was already granted, this re-registers with APNs so a
    // fresh token arrives.
    unawaited(
      _push.permissionStatus().catchError((_) => PushPermission.denied),
    );
  }

  void _onEvent(PushEvent event) {
    switch (event) {
      case PushTokenReceived(:final token):
        _token = token;
        unawaited(_uploadToken());
      case PushMessageReceived(:final payload):
        final id = payload.bookingId;
        if (id != null && _isSignedIn()) {
          unawaited(_bookings.refreshBooking(id));
        }
      case PushTapped(:final payload):
        final link = payload.link;
        if (link != null) _deepLinks.open(link);
    }
  }

  /// Call after login so the server links this device to the new user.
  Future<void> onSignedIn() => _uploadToken();

  Future<void> _uploadToken() async {
    final token = _token;
    if (token == null || !_isSignedIn()) return;
    try {
      await _auth.registerPushToken(token);
    } on AppException catch (e) {
      _log.warning('could not register device', e);
    }
  }

  /// Shown after a booking is created.
  Future<void> askAfterBooking(BuildContext context) async {
    if (_askedThisSession) return;
    _askedThisSession = true;

    final PushPermission status;
    try {
      status = await _push.permissionStatus();
    } on AppException {
      return;
    }
    if (status != PushPermission.notDetermined || !context.mounted) return;

    final allow = await showAdaptiveDialog<bool>(
      context: context,
      builder: (context) => AlertDialog.adaptive(
        title: const Text('Get booking updates?'),
        content: const Text(
          'We will let you know when the provider confirms your booking or '
          'its status changes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Allow'),
          ),
        ],
      ),
    );
    if (allow != true) return;

    final result = await _push.requestPermission().catchError(
      (_) => PushPermission.denied,
    );
    if (result == PushPermission.denied && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Notifications are off. You can turn them on in Settings. '
            'Booking status still updates live in the app.',
          ),
        ),
      );
    }
  }

  void dispose() => unawaited(_subscription?.cancel());
}
