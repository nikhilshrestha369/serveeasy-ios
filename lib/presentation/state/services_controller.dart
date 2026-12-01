import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/connectivity/connectivity_service.dart';
import '../../core/errors/app_exception.dart';
import '../../data/models/service.dart';
import '../../data/remote/services_api.dart';
import '../../data/repositories/service_repository.dart';

/// State of the service list: query, loaded pages, loading/error flags.
class ServicesController extends ChangeNotifier {
  ServicesController(this._repository, this._connectivity) {
    _connectivity.addListener(_onConnectivityChanged);
  }

  static const searchDebounce = Duration(milliseconds: 350);

  final ServiceRepository _repository;
  final ConnectivityService _connectivity;

  ServiceQuery _query = const ServiceQuery();
  List<ServiceItem> _items = const [];
  int _page = 0;
  bool _hasMore = false;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _fromCache = false;
  AppException? _error;
  AppException? _loadMoreError;
  Timer? _debounce;

  /// Each new first-page load gets a new id. A response whose id is no longer
  /// current (the user typed again, changed a filter) is dropped, so a slow
  /// old response can never overwrite a newer one.
  int _requestId = 0;

  ServiceQuery get query => _query;
  List<ServiceItem> get items => _items;
  bool get hasMore => _hasMore;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get fromCache => _fromCache;
  AppException? get error => _error;
  AppException? get loadMoreError => _loadMoreError;
  bool get hasLoaded => _page > 0;
  bool get isEmpty => hasLoaded && !_isLoading && _items.isEmpty;

  Future<void> loadFirstPage() async {
    final id = ++_requestId;
    _isLoading = true;
    _isLoadingMore = false;
    _error = null;
    _loadMoreError = null;
    notifyListeners();
    try {
      final result = await _repository.fetchPage(_query, page: 1);
      if (id != _requestId) return;
      _items = result.items;
      _page = 1;
      _hasMore = result.hasMore;
      _fromCache = result.fromCache;
    } on AppException catch (e) {
      if (id != _requestId) return;
      _error = e;
    } finally {
      if (id == _requestId) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> refresh() => loadFirstPage();

  /// Infinite scroll: called when the list nears its end.
  Future<void> loadMore() async {
    if (_isLoading || _isLoadingMore || !_hasMore || _fromCache) return;
    final id = _requestId;
    _isLoadingMore = true;
    _loadMoreError = null;
    notifyListeners();
    try {
      final result = await _repository.fetchPage(_query, page: _page + 1);
      if (id != _requestId) return;
      _items = [..._items, ...result.items];
      _page = result.page;
      _hasMore = result.hasMore;
    } on AppException catch (e) {
      if (id != _requestId) return;
      _loadMoreError = e;
    } finally {
      if (id == _requestId) {
        _isLoadingMore = false;
        notifyListeners();
      }
    }
  }

  /// Debounced so typing "plumb" sends one request, not five.
  void search(String text) {
    _debounce?.cancel();
    _debounce = Timer(searchDebounce, () {
      if (text.trim() == _query.search) return;
      _applyQuery(_query.copyWith(search: text.trim()));
    });
  }

  void setCategory(String? category) =>
      _applyQuery(_query.copyWith(category: () => category));

  void setPriceRange(double? min, double? max) =>
      _applyQuery(_query.copyWith(minPrice: () => min, maxPrice: () => max));

  /// Sort by distance from the user (location comes from the native module).
  void sortByDistanceFrom(double latitude, double longitude) => _applyQuery(
    _query.copyWith(latitude: () => latitude, longitude: () => longitude),
  );

  void clearDistanceSort() =>
      _applyQuery(_query.copyWith(latitude: () => null, longitude: () => null));

  void _applyQuery(ServiceQuery query) {
    _query = query;
    unawaited(loadFirstPage());
  }

  void _onConnectivityChanged() {
    // Back online after showing saved or failed results: refresh.
    final staleOrFailed = _fromCache || _error != null;
    if (_connectivity.isOnline && hasLoaded && staleOrFailed) {
      unawaited(loadFirstPage());
    }
  }

  /// Logout: forget everything that belonged to the previous user.
  void reset() {
    _debounce?.cancel();
    _requestId++;
    _query = const ServiceQuery();
    _items = const [];
    _page = 0;
    _hasMore = false;
    _isLoading = false;
    _isLoadingMore = false;
    _fromCache = false;
    _error = null;
    _loadMoreError = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _connectivity.removeListener(_onConnectivityChanged);
    super.dispose();
  }
}
