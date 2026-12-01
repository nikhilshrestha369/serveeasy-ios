import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/connectivity/connectivity_service.dart';
import '../../core/errors/app_exception.dart';
import '../../data/models/booking.dart';
import '../../data/repositories/booking_repository.dart';
import '../../domain/booking_status.dart';

/// Immutable state of one "My bookings" tab.
@immutable
class BookingTabState {
  const BookingTabState({
    this.items = const [],
    this.page = 0,
    this.hasMore = false,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.fromCache = false,
    this.error,
  });

  final List<Booking> items;
  final int page;
  final bool hasMore;
  final bool isLoading;
  final bool isLoadingMore;
  final bool fromCache;
  final AppException? error;

  bool get hasLoaded => page > 0;
  bool get isEmpty => hasLoaded && !isLoading && items.isEmpty;

  BookingTabState copyWith({
    List<Booking>? items,
    int? page,
    bool? hasMore,
    bool? isLoading,
    bool? isLoadingMore,
    bool? fromCache,
    AppException? Function()? error,
  }) => BookingTabState(
    items: items ?? this.items,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    fromCache: fromCache ?? this.fromCache,
    error: error != null ? error() : this.error,
  );
}

/// State for the three "My bookings" tabs, kept live by the repository's
/// update stream.
class BookingsController extends ChangeNotifier {
  BookingsController(this._repository, this._connectivity) {
    _updatesSubscription = _repository.updates.listen(_apply);
    _resyncSubscription = _repository.resyncNeeded.listen(
      (_) => unawaited(refreshLoadedTabs()),
    );
    _connectivity.addListener(_onConnectivityChanged);
  }

  final BookingRepository _repository;
  final ConnectivityService _connectivity;
  late final StreamSubscription<Booking> _updatesSubscription;
  late final StreamSubscription<void> _resyncSubscription;

  final Map<BookingTab, BookingTabState> _tabs = {
    for (final tab in BookingTab.values) tab: const BookingTabState(),
  };
  final Set<String> _cancelling = {};

  BookingTabState tab(BookingTab tab) => _tabs[tab]!;
  bool isCancelling(String bookingId) => _cancelling.contains(bookingId);

  /// Loads page 1 of [tab] unless it is already loaded (or [force]).
  Future<void> load(BookingTab tab, {bool force = false}) async {
    final current = _tabs[tab]!;
    if (current.isLoading || (current.hasLoaded && !force)) return;
    _set(tab, current.copyWith(isLoading: true, error: () => null));
    try {
      final result = await _repository.fetchTab(tab);
      _set(
        tab,
        _tabs[tab]!.copyWith(
          items: result.items,
          page: 1,
          hasMore: result.hasMore,
          fromCache: result.fromCache,
          isLoading: false,
        ),
      );
    } on AppException catch (e) {
      _set(tab, _tabs[tab]!.copyWith(isLoading: false, error: () => e));
    }
  }

  Future<void> refresh(BookingTab tab) => load(tab, force: true);

  Future<void> loadMore(BookingTab tab) async {
    final current = _tabs[tab]!;
    if (current.isLoading ||
        current.isLoadingMore ||
        !current.hasMore ||
        current.fromCache) {
      return;
    }
    _set(tab, current.copyWith(isLoadingMore: true));
    try {
      final result = await _repository.fetchTab(tab, page: current.page + 1);
      final latest = _tabs[tab]!;
      final known = latest.items.map((b) => b.id).toSet();
      _set(
        tab,
        latest.copyWith(
          items: [
            ...latest.items,
            ...result.items.where((b) => !known.contains(b.id)),
          ],
          page: result.page,
          hasMore: result.hasMore,
          isLoadingMore: false,
        ),
      );
    } on AppException {
      _set(tab, _tabs[tab]!.copyWith(isLoadingMore: false));
    }
  }

  Future<void> refreshLoadedTabs() => Future.wait([
    for (final tab in BookingTab.values)
      if (_tabs[tab]!.hasLoaded) refresh(tab),
  ]);

  /// Throws [AppException]; the list updates through [_apply] on success.
  Future<void> cancel(Booking booking) async {
    _cancelling.add(booking.id);
    notifyListeners();
    try {
      await _repository.cancel(booking);
    } finally {
      _cancelling.remove(booking.id);
      notifyListeners();
    }
  }

  /// A booking changed (created, cancelled, or a live status event): remove
  /// it from every tab and insert it into the tab its new status belongs to.
  void _apply(Booking booking) {
    for (final tab in BookingTab.values) {
      final state = _tabs[tab]!;
      final items = state.items.where((b) => b.id != booking.id).toList();
      if (booking.status.tab == tab && state.hasLoaded) {
        items
          ..add(booking)
          ..sort(BookingRepository.compareForTab(tab));
      }
      _tabs[tab] = state.copyWith(items: items);
    }
    notifyListeners();
  }

  void _onConnectivityChanged() {
    if (!_connectivity.isOnline) return;
    for (final tab in BookingTab.values) {
      final state = _tabs[tab]!;
      if (state.hasLoaded && (state.fromCache || state.error != null)) {
        unawaited(refresh(tab));
      }
    }
  }

  void _set(BookingTab tab, BookingTabState state) {
    _tabs[tab] = state;
    notifyListeners();
  }

  void reset() {
    for (final tab in BookingTab.values) {
      _tabs[tab] = const BookingTabState();
    }
    _cancelling.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_updatesSubscription.cancel());
    unawaited(_resyncSubscription.cancel());
    _connectivity.removeListener(_onConnectivityChanged);
    super.dispose();
  }
}
