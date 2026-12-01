import '../../core/connectivity/connectivity_service.dart';
import '../../core/errors/app_exception.dart';
import '../local/cache_store.dart';
import '../models/service.dart';
import '../remote/services_api.dart';

/// A page of services plus where it came from.
class ServicesPage {
  const ServicesPage({
    required this.items,
    required this.page,
    required this.hasMore,
    required this.fromCache,
  });

  final List<ServiceItem> items;
  final int page;
  final bool hasMore;

  /// True when the device is offline and these are saved results.
  final bool fromCache;
}

/// Network-first with cache fallback: when online, always ask the server and
/// update the cache; when offline (or the request fails to reach the server),
/// serve what was saved.
class ServiceRepository {
  ServiceRepository({
    required ServicesApi api,
    required CacheStore cache,
    required ConnectivityService connectivity,
  }) : _api = api,
       _cache = cache,
       _connectivity = connectivity;

  static const pageSize = 10;

  final ServicesApi _api;
  final CacheStore _cache;
  final ConnectivityService _connectivity;

  Future<ServicesPage> fetchPage(
    ServiceQuery query, {
    required int page,
    int size = pageSize,
  }) async {
    if (_connectivity.isOnline) {
      try {
        final result = await _api.list(query, page: page, size: size);
        await _cache.saveServiceList(
          query.cacheKey,
          result.items,
          append: page > 1,
        );
        return ServicesPage(
          items: result.items,
          page: page,
          hasMore: result.hasMore,
          fromCache: false,
        );
      } on NetworkException {
        // Fall through to the cache.
      }
    }
    // Offline the whole saved list is returned as one page.
    final cached = page == 1 ? _cache.readServiceList(query.cacheKey) : null;
    if (cached == null) {
      throw const OfflineException(
        'You are offline and these results have not been saved yet.',
      );
    }
    return ServicesPage(
      items: cached,
      page: 1,
      hasMore: false,
      fromCache: true,
    );
  }

  Future<ServiceItem> getService(String id) async {
    if (_connectivity.isOnline) {
      try {
        final service = await _api.get(id);
        await _cache.saveService(service);
        return service;
      } on NetworkException {
        // Fall through to the cache.
      }
    }
    final cached = _cache.readService(id);
    if (cached == null) throw const OfflineException();
    return cached;
  }

  /// Slots change every minute, so they are never served from the cache.
  Future<List<TimeSlot>> slots(String serviceId, DateTime date) {
    if (!_connectivity.isOnline) throw const OfflineException();
    return _api.slots(serviceId, date);
  }
}
