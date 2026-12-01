import 'dart:async';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serveeasy/data/models/booking.dart';
import 'package:serveeasy/data/remote/booking_socket.dart';
import 'package:serveeasy/domain/booking_status.dart';

/// Random whose nextDouble() is always 0.5, so jitter is exactly 1.0.
class _NoJitter implements Random {
  @override
  double nextDouble() => 0.5;
  @override
  int nextInt(int max) => 0;
  @override
  bool nextBool() => false;
}

/// Server the client connects to. Each connection is a StreamController the
/// test can push frames into or fail.
class _FakeServer {
  final connections = <StreamController<String>>[];
  int attempts = 0;
  int refuseNext = 0;

  Future<SocketConnection> connect(String token) async {
    attempts++;
    if (refuseNext > 0) {
      refuseNext--;
      throw Exception('connection refused');
    }
    final controller = StreamController<String>();
    connections.add(controller);
    return SocketConnection(
      messages: controller.stream,
      close: () => controller.close(),
    );
  }
}

void main() {
  late _FakeServer server;
  late BookingSocketClient client;

  setUp(() {
    server = _FakeServer();
    client = BookingSocketClient(connect: server.connect, random: _NoJitter());
  });

  test('backoff doubles from 1s and caps at 30s', () {
    expect(client.backoffFor(0), const Duration(seconds: 1));
    expect(client.backoffFor(1), const Duration(seconds: 2));
    expect(client.backoffFor(4), const Duration(seconds: 16));
    expect(client.backoffFor(5), const Duration(seconds: 30));
    expect(client.backoffFor(50), const Duration(seconds: 30));
  });

  test('jitter stays within ±20%', () {
    final jittery = BookingSocketClient(
      connect: server.connect,
      random: Random(42),
    );
    for (var i = 0; i < 100; i++) {
      final ms = jittery.backoffFor(2).inMilliseconds;
      expect(ms, inInclusiveRange(3200, 4800));
    }
  });

  test('parses events and skips malformed frames', () {
    fakeAsync((async) {
      final events = <BookingStatusEvent>[];
      client.events.listen(events.add);
      client.start('token');
      async.flushMicrotasks();
      expect(client.status, SocketStatus.connected);

      server.connections.single
        ..add('not json')
        ..add(
          '{"booking_id":"b1","status":"CONFIRMED",'
          '"updated_at":"2026-12-01T10:00:00Z"}',
        );
      async.flushMicrotasks();

      expect(events.single.status, BookingStatus.confirmed);
      expect(client.status, SocketStatus.connected);
    });
  });

  test('reconnects after a drop with backoff and signals resync', () {
    fakeAsync((async) {
      var resyncs = 0;
      client.onReconnected.listen((_) => resyncs++);
      client.start('token');
      async.flushMicrotasks();

      server.connections.single.addError(Exception('network drop'));
      async.flushMicrotasks();
      expect(client.status, SocketStatus.reconnecting);

      async.elapse(const Duration(milliseconds: 900));
      expect(server.attempts, 1, reason: 'still waiting for the 1s backoff');

      async.elapse(const Duration(milliseconds: 200));
      expect(server.attempts, 2);
      expect(client.status, SocketStatus.connected);
      expect(resyncs, 1);
    });
  });

  test('failed connects back off 1s, then 2s', () {
    fakeAsync((async) {
      server.refuseNext = 2;
      client.start('token');
      async.flushMicrotasks();
      expect(server.attempts, 1);

      async.elapse(const Duration(seconds: 1));
      expect(server.attempts, 2);

      async.elapse(const Duration(milliseconds: 1900));
      expect(server.attempts, 2);
      async.elapse(const Duration(milliseconds: 100));
      expect(server.attempts, 3);
      expect(client.status, SocketStatus.connected);
    });
  });

  test('stop() cancels pending reconnects', () {
    fakeAsync((async) {
      client.start('token');
      async.flushMicrotasks();
      server.connections.single.addError(Exception('drop'));
      async.flushMicrotasks();

      client.stop();
      async.elapse(const Duration(minutes: 5));
      expect(server.attempts, 1);
      expect(client.status, SocketStatus.disconnected);
    });
  });

  test('pause() stops retrying; resume() connects immediately', () {
    fakeAsync((async) {
      client.start('token');
      async.flushMicrotasks();

      client.pause();
      async.elapse(const Duration(minutes: 5));
      expect(server.attempts, 1);
      expect(client.status, SocketStatus.disconnected);

      client.resume();
      async.flushMicrotasks();
      expect(server.attempts, 2);
      expect(client.status, SocketStatus.connected);
    });
  });
}
