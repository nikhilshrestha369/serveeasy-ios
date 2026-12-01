import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/errors/app_exception.dart';
import '../../data/models/booking.dart';
import '../../data/repositories/booking_repository.dart';

/// State of one booking detail screen. Created per screen and disposed with
/// it, so its stream subscription does not outlive the screen.
class BookingDetailController extends ChangeNotifier {
  BookingDetailController(this._repository, this.bookingId) {
    _subscription = _repository.updates.where((b) => b.id == bookingId).listen((
      b,
    ) {
      _booking = b;
      notifyListeners();
    });
  }

  final BookingRepository _repository;
  final String bookingId;
  late final StreamSubscription<Booking> _subscription;

  Booking? _booking;
  bool _isLoading = false;
  bool _isCancelling = false;
  AppException? _error;

  Booking? get booking => _booking;
  bool get isLoading => _isLoading;
  bool get isCancelling => _isCancelling;
  AppException? get error => _error;

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _booking = await _repository.getBooking(bookingId);
    } on AppException catch (e) {
      _error = e;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Throws [AppException] so the screen can show it.
  Future<void> cancel() async {
    final booking = _booking;
    if (booking == null || _isCancelling) return;
    _isCancelling = true;
    notifyListeners();
    try {
      _booking = await _repository.cancel(booking);
    } finally {
      _isCancelling = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
