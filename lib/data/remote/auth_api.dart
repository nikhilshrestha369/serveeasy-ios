import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../models/user.dart';

class AuthApi {
  AuthApi(this._dio);

  final Dio _dio;

  Future<AuthSession> login({
    required String email,
    required String password,
  }) => guardApi(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/auth/login',
      data: {'email': email, 'password': password},
    );
    return AuthSession.fromLoginJson(res.data!);
  });

  /// The API signs the user in straight after registration.
  Future<AuthSession> register({
    required String name,
    required String email,
    required String password,
  }) => guardApi(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/auth/register',
      data: {'name': name, 'email': email, 'password': password},
    );
    return AuthSession.fromLoginJson(res.data!);
  });

  Future<void> registerDevice(String pushToken) => guardApi(
    () => _dio.post<void>(
      '/devices',
      data: {'token': pushToken, 'platform': 'ios'},
    ),
  );
}
