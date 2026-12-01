import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../../domain/booking_status.dart';
import '../models/booking.dart';
import '../models/page_result.dart';

class BookingsApi {
  BookingsApi(this._dio);

  final Dio _dio;

  Future<Booking> create({
    required String serviceId,
    required DateTime slotStart,
    String? notes,
  }) => guardApi(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/bookings',
      data: {
        'service_id': serviceId,
        'slot_start': slotStart.toUtc().toIso8601String(),
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      },
    );
    return Booking.fromJson(res.data!);
  });

  Future<PageResult<Booking>> mine({
    required List<BookingStatus> statuses,
    required int page,
    int size = 20,
  }) => guardApi(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/bookings/me',
      queryParameters: {
        'status': statuses.map((s) => s.wireName).join(','),
        'page': page,
        'size': size,
      },
    );
    return PageResult.fromJson(res.data!, Booking.fromJson);
  });

  Future<Booking> get(String id) => guardApi(() async {
    final res = await _dio.get<Map<String, dynamic>>('/bookings/$id');
    return Booking.fromJson(res.data!);
  });

  Future<Booking> cancel(String id) => guardApi(() async {
    final res = await _dio.post<Map<String, dynamic>>('/bookings/$id/cancel');
    return Booking.fromJson(res.data!);
  });
}
