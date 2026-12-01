import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'mock_backend.dart';

/// Plugs the [MockBackend] into Dio at the transport level.
///
/// Because it replaces only the HTTP adapter, every interceptor (auth header,
/// logging, 401 handling) still runs exactly as it would against a real
/// server. Switching to the real API is just "do not install this adapter".
class MockHttpAdapter implements HttpClientAdapter {
  MockHttpAdapter(
    this.backend, {
    this.minLatency = const Duration(milliseconds: 250),
    this.maxLatency = const Duration(milliseconds: 900),
    Random? random,
  }) : _random = random ?? Random();

  final MockBackend backend;
  final Duration minLatency;
  final Duration maxLatency;
  final Random _random;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final spread = maxLatency.inMilliseconds - minLatency.inMilliseconds;
    final latency =
        minLatency.inMilliseconds + (spread > 0 ? _random.nextInt(spread) : 0);
    if (latency > 0) {
      await Future<void>.delayed(Duration(milliseconds: latency));
    }

    final basePath = Uri.parse(options.baseUrl).path;
    var path = options.uri.path;
    if (basePath.isNotEmpty && path.startsWith(basePath)) {
      path = path.substring(basePath.length);
    }

    final data = options.data;
    final response = await backend.handle(
      MockRequest(
        method: options.method,
        path: path,
        query: options.uri.queryParameters,
        body: data is Map ? Map<String, dynamic>.from(data) : null,
        headers: options.headers.map((k, v) => MapEntry(k, '$v')),
      ),
    );

    return ResponseBody.fromString(
      response.body == null ? '' : jsonEncode(response.body),
      response.statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
