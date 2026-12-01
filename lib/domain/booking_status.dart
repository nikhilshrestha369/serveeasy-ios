/// Booking lifecycle. This is the single place that decides which status
/// changes are legal; both the UI (which buttons to show) and the mock backend
/// use it, so they cannot disagree.
///
/// ```
/// PENDING ──► CONFIRMED ──► IN_PROGRESS ──► COMPLETED
///    │            │
///    └────────────┴──► CANCELLED
/// ```
enum BookingStatus {
  pending('PENDING'),
  confirmed('CONFIRMED'),
  inProgress('IN_PROGRESS'),
  completed('COMPLETED'),
  cancelled('CANCELLED');

  const BookingStatus(this.wireName);

  /// Value used in the REST and WebSocket payloads.
  final String wireName;

  static BookingStatus fromWire(String value) {
    for (final status in values) {
      if (status.wireName == value) return status;
    }
    throw FormatException('Unknown booking status: $value');
  }

  Set<BookingStatus> get allowedNext => switch (this) {
    pending => const {confirmed, cancelled},
    confirmed => const {inProgress, cancelled},
    inProgress => const {completed},
    completed => const {},
    cancelled => const {},
  };

  bool canTransitionTo(BookingStatus next) => allowedNext.contains(next);

  /// Customers may cancel only before the work has started.
  bool get canBeCancelledByCustomer => canTransitionTo(cancelled);

  bool get isTerminal => allowedNext.isEmpty;

  /// The "My bookings" tab this status belongs to.
  BookingTab get tab => switch (this) {
    pending || confirmed || inProgress => BookingTab.upcoming,
    completed => BookingTab.completed,
    cancelled => BookingTab.cancelled,
  };

  String get label => switch (this) {
    pending => 'Pending',
    confirmed => 'Confirmed',
    inProgress => 'In progress',
    completed => 'Completed',
    cancelled => 'Cancelled',
  };
}

enum BookingTab {
  upcoming('Upcoming'),
  completed('Completed'),
  cancelled('Cancelled');

  const BookingTab(this.label);

  final String label;

  List<BookingStatus> get statuses =>
      BookingStatus.values.where((s) => s.tab == this).toList();
}
