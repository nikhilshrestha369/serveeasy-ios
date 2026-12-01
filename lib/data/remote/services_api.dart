import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../models/page_result.dart';
import '../models/service.dart';

/// Filters for GET /services. `min_price` / `max_price` are an extension to
/// the contract in the brief, used by the price-range filter.
class ServiceQuery {
  const ServiceQuery({
    this.search = '',
    this.category,
    this.minPrice,
    this.maxPrice,
    this.latitude,
    this.longitude,
  });

  final String search;
  final String? category;
  final double? minPrice;
  final double? maxPrice;

  /// When set, the server adds `distance_km` and sorts by distance.
  final double? latitude;
  final double? longitude;

  bool get sortsByDistance => latitude != null && longitude != null;

  /// Key used to cache the first page of each distinct query.
  String get cacheKey =>
      'q=$search|c=${category ?? ''}|min=${minPrice ?? ''}|max=${maxPrice ?? ''}|geo=$sortsByDistance';

  ServiceQuery copyWith({
    String? search,
    String? Function()? category,
    double? Function()? minPrice,
    double? Function()? maxPrice,
    double? Function()? latitude,
    double? Function()? longitude,
  }) => ServiceQuery(
    search: search ?? this.search,
    category: category != null ? category() : this.category,
    minPrice: minPrice != null ? minPrice() : this.minPrice,
    maxPrice: maxPrice != null ? maxPrice() : this.maxPrice,
    latitude: latitude != null ? latitude() : this.latitude,
    longitude: longitude != null ? longitude() : this.longitude,
  );
}

class ServicesApi {
  ServicesApi(this._dio);

  final Dio _dio;

  Future<PageResult<ServiceItem>> list(
    ServiceQuery query, {
    required int page,
    int size = 10,
  }) => guardApi(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/services',
      queryParameters: {
        'page': page,
        'size': size,
        if (query.search.isNotEmpty) 'q': query.search,
        if (query.category != null) 'category': query.category,
        if (query.minPrice != null) 'min_price': query.minPrice,
        if (query.maxPrice != null) 'max_price': query.maxPrice,
        if (query.sortsByDistance) ...{
          'lat': query.latitude,
          'lng': query.longitude,
        },
      },
    );
    return PageResult.fromJson(res.data!, ServiceItem.fromJson);
  });

  Future<ServiceItem> get(String id) => guardApi(() async {
    final res = await _dio.get<Map<String, dynamic>>('/services/$id');
    return ServiceItem.fromJson(res.data!);
  });

  /// [date] is sent as YYYY-MM-DD.
  Future<List<TimeSlot>> slots(String serviceId, DateTime date) =>
      guardApi(() async {
        final day =
            '${date.year.toString().padLeft(4, '0')}-'
            '${date.month.toString().padLeft(2, '0')}-'
            '${date.day.toString().padLeft(2, '0')}';
        final res = await _dio.get<Map<String, dynamic>>(
          '/services/$serviceId/slots',
          queryParameters: {'date': day},
        );
        return (res.data!['items'] as List<dynamic>)
            .map((e) => TimeSlot.fromJson(e as Map<String, dynamic>))
            .toList();
      });
}
