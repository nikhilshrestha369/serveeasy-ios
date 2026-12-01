import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/io.dart';

import '../../core/logging/app_logger.dart';
import '../mock/mock_backend.dart';
import '../models/booking.dart';

/// One open socket: incoming text frames plus a way to close it.
class SocketConnection {
  const SocketConnection({required this.messages, required this.close});

  final Stream<String> messages;
  final Future<void> Function() close;
}

/// Opens a connection for a token. Completes when the socket is open, throws
/// if it cannot connect.
typedef SocketConnector = Future<SocketConnection> Function(String token);

/// Real WebSocket: WS /ws/bookings with the token in the Authorization header.
SocketConnector webSocketConnector(String url) => (token) async {
  final channel = IOWebSocketChannel.connect(
    Uri.parse(url),
    headers: {'Authorization': 'Bearer $token'},
    pingInterval: const Duration(seconds: 20),
  );
  await channel.ready;
  return SocketConnection(
    messages: channel.stream.map((message) => message as String),
    close: () => channel.sink.close(),
  );
};

/// Fake socket served by the in-app mock backend.
SocketConnector mockSocketConnector(MockBackend backend) =>
    (token) async => SocketConnection(
      messages: backend.openSocket(token),
      close: () async {},
    );

enum SocketStatus { disconnected, connecting, connected, reconnecting }

/// Keeps a live booking-status socket open while the user is signed in.
///
/// - After a drop it reconnects with exponential backoff
///   (1s, 2s, 4s ... capped at 30s) plus ±20% jitter, so many clients do not
///   all reconnect at the same moment after a server restart.
/// - [pause] / [resume] let the repository stop retrying while the device is
///   offline, which saves battery.
/// - [onReconnected] fires after a reconnect: events may have been missed
///   while disconnected, so listeners should refetch.
class BookingSocketClient {
  BookingSocketClient({
    required SocketConnector connect,
    this.initialBackoff = const Duration(seconds: 1),
    this.maxBackoff = const Duration(seconds: 30),
    Random? random,
  }) : _connect = connect,
       _random = random ?? Random();

  static const _log = AppLogger('BookingSocket');

  final SocketConnector _connect;
  final Duration initialBackoff;
  final Duration maxBackoff;
  final Random _random;

  final _events = StreamController<BookingStatusEvent>.broadcast();
  final _statuses = StreamController<SocketStatus>.broadcast();
  final _reconnected = StreamController<void>.broadcast();

  String? _token;
  SocketConnection? _connection;
  StreamSubscription<String>? _subscription;
  Timer? _retryTimer;
  int _attempt = 0;
  bool _hasConnectedBefore = false;
  bool _paused = false;

  /// Bumped on every connect/stop so callbacks from an old connection that
  /// arrive late are ignored.
  int _generation = 0;

  SocketStatus _status = SocketStatus.disconnected;
  SocketStatus get status => _status;

  Stream<BookingStatusEvent> get events => _events.stream;
  Stream<SocketStatus> get statusChanges => _statuses.stream;
  Stream<void> get onReconnected => _reconnected.stream;

  void start(String token) {
    _token = token;
    _paused = false;
    _hasConnectedBefore = false;
    _attempt = 0;
    _restart();
  }

  /// Sign-out: close and forget the token.
  void stop() {
    _token = null;
    _shutDown();
  }

  /// Device went offline: close and stop retrying, but keep the token.
  void pause() {
    if (_token == null) return;
    _paused = true;
    _shutDown();
  }

  /// Device is back online: connect immediately with a fresh backoff.
  void resume() {
    if (_token == null || !_paused) return;
    _paused = false;
    _attempt = 0;
    _restart();
  }

  void _restart() {
    _retryTimer?.cancel();
    _closeConnection();
    unawaited(_open());
  }

  void _shutDown() {
    _generation++;
    _retryTimer?.cancel();
    _closeConnection();
    _setStatus(SocketStatus.disconnected);
  }

  Future<void> _open() async {
    final token = _token;
    if (token == null || _paused) return;
    final generation = ++_generation;
    _setStatus(
      _hasConnectedBefore ? SocketStatus.reconnecting : SocketStatus.connecting,
    );
    try {
      final connection = await _connect(token);
      if (generation != _generation) {
        await connection.close(); // stopped while we were connecting
        return;
      }
      _connection = connection;
      _attempt = 0;
      _subscription = connection.messages.listen(
        _onMessage,
        onError: (Object error) => _onDropped(generation, error),
        onDone: () => _onDropped(generation, null),
        cancelOnError: true,
      );
      final isReconnect = _hasConnectedBefore;
      _hasConnectedBefore = true;
      _setStatus(SocketStatus.connected);
      if (isReconnect) _reconnected.add(null);
    } catch (error) {
      if (generation != _generation) return;
      _log.warning('connect failed', error);
      _scheduleRetry();
    }
  }

  void _onMessage(String text) {
    try {
      final json = jsonDecode(text) as Map<String, dynamic>;
      _events.add(BookingStatusEvent.fromJson(json));
    } catch (error) {
      // A bad frame must not kill the connection.
      _log.warning('ignored malformed message', error);
    }
  }

  void _onDropped(int generation, Object? error) {
    if (generation != _generation || _token == null) return;
    _log.info('connection dropped${error == null ? '' : ': $error'}');
    _closeConnection();
    _scheduleRetry();
  }

  void _scheduleRetry() {
    final delay = backoffFor(_attempt++);
    _log.debug('reconnecting in ${delay.inMilliseconds}ms');
    _setStatus(SocketStatus.reconnecting);
    _retryTimer = Timer(delay, () => unawaited(_open()));
  }

  /// Exponential backoff with ±20% jitter, capped at [maxBackoff].
  @visibleForTesting
  Duration backoffFor(int attempt) {
    final exponential =
        initialBackoff.inMilliseconds * pow(2, min(attempt, 16));
    final capped = min(
      exponential.toDouble(),
      maxBackoff.inMilliseconds.toDouble(),
    );
    final jitter = 0.8 + _random.nextDouble() * 0.4;
    return Duration(milliseconds: (capped * jitter).round());
  }

  void _closeConnection() {
    unawaited(_subscription?.cancel());
    _subscription = null;
    final connection = _connection;
    _connection = null;
    if (connection != null) unawaited(connection.close());
  }

  void _setStatus(SocketStatus status) {
    if (_status == status) return;
    _status = status;
    _statuses.add(status);
  }

  void dispose() {
    stop();
    unawaited(_events.close());
    unawaited(_statuses.close());
    unawaited(_reconnected.close());
  }
}
