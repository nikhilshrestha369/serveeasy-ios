import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:serveeasy_native/serveeasy_native.dart';

/// Tells the app whether it is online.
///
/// It combines the device's network state with a "simulate offline" switch,
/// so offline behaviour can be shown in the demo without turning off the
/// Mac's Wi-Fi. A ChangeNotifier drives the offline banner; [changes] is for
/// non-UI code that needs to react when the state flips.
///
/// "Connected to Wi-Fi" does not guarantee the server is reachable, so the
/// repositories also fall back to the cache on a [NetworkException].
class ConnectivityService extends ChangeNotifier {
  ConnectivityService({
    required Future<bool> Function() checkOnline,
    required Stream<bool> onlineChanges,
  }) : _checkOnline = checkOnline,
       _onlineChanges = onlineChanges;

  /// iOS: `NWPathMonitor` in the native Swift module, over an EventChannel.
  /// The monitor reports the current state as soon as it starts, so the
  /// first event is the initial value (assume online if it is slow).
  factory ConnectivityService.native({EventChannel? channel}) {
    final updates = (channel ?? const EventChannel(NativeChannels.connectivity))
        .receiveBroadcastStream()
        .map((event) => event == true);
    return ConnectivityService(
      checkOnline: () => updates.first.timeout(
        const Duration(seconds: 2),
        onTimeout: () => true,
      ),
      onlineChanges: updates,
    );
  }

  /// Platforms without the native module (the Android preview): assume
  /// online. Offline can still be simulated, and requests that fail with a
  /// network error still fall back to the cache.
  factory ConnectivityService.assumeOnline() => ConnectivityService(
    checkOnline: () async => true,
    onlineChanges: const Stream.empty(),
  );

  final Future<bool> Function() _checkOnline;
  final Stream<bool> _onlineChanges;
  final _changes = StreamController<bool>.broadcast();
  StreamSubscription<bool>? _subscription;

  bool _deviceOnline = true;
  bool _simulatedOffline = false;

  bool get isOnline => _deviceOnline && !_simulatedOffline;
  bool get isSimulatingOffline => _simulatedOffline;

  /// Emits the new value each time [isOnline] changes.
  Stream<bool> get changes => _changes.stream;

  Future<void> start() async {
    final online = await _checkOnline();
    _update(() => _deviceOnline = online);
    _subscription = _onlineChanges.listen(
      (online) => _update(() => _deviceOnline = online),
    );
  }

  void setSimulatedOffline(bool value) =>
      _update(() => _simulatedOffline = value);

  void _update(void Function() change) {
    final before = isOnline;
    change();
    if (before != isOnline) {
      _changes.add(isOnline);
      notifyListeners();
    }
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    unawaited(_changes.close());
    super.dispose();
  }
}
