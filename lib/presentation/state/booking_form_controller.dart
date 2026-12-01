import 'package:flutter/foundation.dart';

import '../../core/errors/app_exception.dart';
import '../../data/models/booking.dart';
import '../../data/models/service.dart';
import '../../data/repositories/booking_repository.dart';
import '../../data/repositories/service_repository.dart';

/// State of the "Book a slot" screen: chosen day, its slots, chosen slot.
class BookingFormController extends ChangeNotifier {
  BookingFormController({
    required ServiceRepository services,
    required BookingRepository bookings,
    required this.serviceId,
    DateTime Function()? clock,
  }) : _services = services,
       _bookings = bookings,
       _now = clock ?? DateTime.now {
    final today = _now();
    _selectedDate = DateTime(today.year, today.month, today.day);
  }

  /// How far ahead customers can book.
  static const bookingWindowDays = 14;

  final ServiceRepository _services;
  final BookingRepository _bookings;
  final String serviceId;
  final DateTime Function() _now;

  late DateTime _selectedDate;
  List<TimeSlot> _slots = const [];
  TimeSlot? _selectedSlot;
  bool _loadingSlots = false;
  bool _submitting = false;
  AppException? _slotsError;
  int _slotsRequest = 0;

  DateTime get selectedDate => _selectedDate;
  List<TimeSlot> get slots => _slots;
  TimeSlot? get selectedSlot => _selectedSlot;
  bool get isLoadingSlots => _loadingSlots;
  bool get isSubmitting => _submitting;
  AppException? get slotsError => _slotsError;
  bool get canSubmit => _selectedSlot != null && !_submitting;

  /// Today and the next 13 days. `DateTime(y, m, d + i)` rolls over month
  /// ends correctly (Dec 31 + 1 = Jan 1).
  List<DateTime> get selectableDates {
    final now = _now();
    return [
      for (var i = 0; i < bookingWindowDays; i++)
        DateTime(now.year, now.month, now.day + i),
    ];
  }

  Future<void> selectDate(DateTime date) async {
    _selectedDate = DateTime(date.year, date.month, date.day);
    _selectedSlot = null;
    await loadSlots();
  }

  Future<void> loadSlots() async {
    final request = ++_slotsRequest;
    _loadingSlots = true;
    _slotsError = null;
    notifyListeners();
    try {
      final slots = await _services.slots(serviceId, _selectedDate);
      if (request != _slotsRequest) return;
      _slots = slots;
    } on AppException catch (e) {
      if (request != _slotsRequest) return;
      _slots = const [];
      _slotsError = e;
    } finally {
      if (request == _slotsRequest) {
        _loadingSlots = false;
        notifyListeners();
      }
    }
  }

  void selectSlot(TimeSlot slot) {
    if (!slot.isAvailable) return;
    _selectedSlot = slot;
    notifyListeners();
  }

  /// Creates the booking. On 409 (someone else took the slot) the slots are
  /// reloaded and the error is rethrown so the screen can explain it.
  Future<Booking> submit({String? notes}) async {
    final slot = _selectedSlot;
    if (slot == null) {
      throw const ValidationException('Pick a time slot first.');
    }
    _submitting = true;
    notifyListeners();
    try {
      return await _bookings.create(
        serviceId: serviceId,
        slotStart: slot.start,
        notes: notes?.trim(),
      );
    } on ConflictException {
      _selectedSlot = null;
      await loadSlots();
      rethrow;
    } finally {
      _submitting = false;
      notifyListeners();
    }
  }
}
