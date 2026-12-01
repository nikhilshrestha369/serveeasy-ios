import 'dart:async';

import 'package:dio/dio.dart';

import '../errors/app_exception.dart';
import '../logging/app_logger.dart';

/// Holds the current access token in memory.
///
/// The Keychain is the durable copy; reading it through a platform channel on
/// every request would be slow, so the session layer loads it once at
/// startup and keeps this holder in sync.
class TokenHolder {
  String? token;
}

/// Adds `Authorization: Bearer <token>` and reports expired sessions.
class AuthInterceptor extends Interceptor {
  AuthInterceptor(this._tokens, this._onSessionExpired);

  final TokenHolder _tokens;
  final void Function() _onSessionExpired;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = _tokens.token;
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    // A 401 on a request that carried a token means the session is no longer
    // valid. A 401 from /auth/login (wrong password) carries no token and
    // must not trigger a logout.
    final hadToken = err.requestOptions.headers.containsKey('Authorization');
    if (err.response?.statusCode == 401 && hadToken) {
      _onSessionExpired();
    }
    handler.next(err);
  }
}

/// Logs method, path, status and duration. Never headers or bodies, because
/// they can contain the token and personal data.
class LoggingInterceptor extends Interceptor {
  static const _log = AppLogger('HTTP');
  static const _startKey = 'started_at';

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[_startKey] = DateTime.now();
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    _log.debug(_line(response.requestOptions, response.statusCode));
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _log.warning(_line(err.requestOptions, err.response?.statusCode, err.type));
    handler.next(err);
  }

  String _line(RequestOptions o, int? status, [DioExceptionType? type]) {
    final started = o.extra[_startKey] as DateTime?;
    final ms = started == null
        ? '?'
        : DateTime.now().difference(started).inMilliseconds;
    return '${o.method} ${o.path} -> ${status ?? type?.name} (${ms}ms)';
  }
}

/// Builds the single Dio instance used by every API class.
Dio createDio({
  required String baseUrl,
  required TokenHolder tokens,
  required void Function() onSessionExpired,
  HttpClientAdapter? adapter,
}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      contentType: Headers.jsonContentType,
      responseType: ResponseType.json,
    ),
  );
  if (adapter != null) dio.httpClientAdapter = adapter;
  dio.interceptors.addAll([
    AuthInterceptor(tokens, onSessionExpired),
    LoggingInterceptor(),
  ]);
  return dio;
}

/// Runs [request] and converts any Dio failure into an [AppException].
Future<T> guardApi<T>(Future<T> Function() request) async {
  try {
    return await request();
  } on DioException catch (e) {
    throw mapDioException(e);
  }
}

AppException mapDioException(DioException e) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.connectionError:
      return const NetworkException();
    case DioExceptionType.badResponse:
      return _fromResponse(e.response);
    case DioExceptionType.transformTimeout:
    case DioExceptionType.cancel:
    case DioExceptionType.badCertificate:
    case DioExceptionType.unknown:
      return UnknownException(e.message ?? 'Unexpected error.');
  }
}

AppException _fromResponse(Response<dynamic>? response) {
  final status = response?.statusCode ?? 0;
  final data = response?.data;
  final error = data is Map && data['error'] is Map
      ? Map<String, dynamic>.from(data['error'] as Map)
      : const <String, dynamic>{};
  final message = error['message'] as String?;
  final code = error['code'] as String?;

  return switch (status) {
    400 => ValidationException(
      message ?? 'Invalid request.',
      fieldErrors: error['fields'] is Map
          ? Map<String, String>.from(error['fields'] as Map)
          : const {},
    ),
    401 =>
      message == null
          ? const UnauthorizedException()
          : UnauthorizedException(message),
    404 => NotFoundException(message ?? 'Not found.'),
    409 => ConflictException(message ?? 'Conflict.', code: code),
    >= 500 => const ServerException(),
    _ => UnknownException(message ?? 'Unexpected response ($status).'),
  };
}
