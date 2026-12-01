import '../../domain/booking_status.dart';

/// One entry in a booking's status timeline.
class StatusChange {
  const StatusChange({required this.status, required this.at});

  factory StatusChange.fromJson(Map<String, dynamic> json) => StatusChange(
    status: BookingStatus.fromWire(json['status'] as String),
    at: DateTime.parse(json['at'] as String),
  );

  final BookingStatus status;
  final DateTime at;

  Map<String, dynamic> toJson() => {
    'status': status.wireName,
    'at': at.toUtc().toIso8601String(),
  };
}

class Booking {
  const Booking({
    required this.id,
    required this.serviceId,
    required this.serviceName,
    required this.providerName,
    required this.slotStart,
    required this.slotEnd,
    required this.price,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.history,
    this.notes,
  });

  factory Booking.fromJson(Map<String, dynamic> json) => Booking(
    id: json['id'] as String,
    serviceId: json['service_id'] as String,
    serviceName: json['service_name'] as String,
    providerName: json['provider_name'] as String,
    slotStart: DateTime.parse(json['slot_start'] as String),
    slotEnd: DateTime.parse(json['slot_end'] as String),
    price: (json['price'] as num).toDouble(),
    notes: json['notes'] as String?,
    status: BookingStatus.fromWire(json['status'] as String),
    createdAt: DateTime.parse(json['created_at'] as String),
    updatedAt: DateTime.parse(json['updated_at'] as String),
    history: (json['history'] as List<dynamic>? ?? const [])
        .map((e) => StatusChange.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  final String id;
  final String serviceId;
  final String serviceName;
  final String providerName;
  final DateTime slotStart;
  final DateTime slotEnd;
  final double price;
  final String? notes;
  final BookingStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<StatusChange> history;

  bool get canCancel => status.canBeCancelledByCustomer;

  /// Returns a copy with a new status appended to the timeline.
  Booking withStatus(BookingStatus next, DateTime at) => Booking(
    id: id,
    serviceId: serviceId,
    serviceName: serviceName,
    providerName: providerName,
    slotStart: slotStart,
    slotEnd: slotEnd,
    price: price,
    notes: notes,
    status: next,
    createdAt: createdAt,
    updatedAt: at,
    history: [
      ...history,
      StatusChange(status: next, at: at),
    ],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'service_id': serviceId,
    'service_name': serviceName,
    'provider_name': providerName,
    'slot_start': slotStart.toUtc().toIso8601String(),
    'slot_end': slotEnd.toUtc().toIso8601String(),
    'price': price,
    'notes': notes,
    'status': status.wireName,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'history': history.map((h) => h.toJson()).toList(),
  };
}

/// Message pushed on WS /ws/bookings when an admin changes a status.
class BookingStatusEvent {
  const BookingStatusEvent({
    required this.bookingId,
    required this.status,
    required this.updatedAt,
  });

  factory BookingStatusEvent.fromJson(Map<String, dynamic> json) =>
      BookingStatusEvent(
        bookingId: json['booking_id'] as String,
        status: BookingStatus.fromWire(json['status'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );

  final String bookingId;
  final BookingStatus status;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
    'booking_id': bookingId,
    'status': status.wireName,
    'updated_at': updatedAt.toUtc().toIso8601String(),
  };
}
