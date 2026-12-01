import 'dart:async';

import 'package:flutter/services.dart';
import 'package:serveeasy_native/serveeasy_native.dart';

import 'native_call.dart';

/// A coordinate from the location module.
class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);

  factory GeoPoint.fromMap(Map<Object?, Object?> map) => GeoPoint(
    (map['lat']! as num).toDouble(),
    (map['lng']! as num).toDouble(),
  );

  final double latitude;
  final double longitude;

  @override
  String toString() => 'GeoPoint($latitude, $longitude)';
}

/// The device location, provided on iOS by the native Swift Core Location
/// module (MethodChannel for one-off reads, EventChannel for updates).
///
/// Errors are thrown as `NativeException` with codes PERMISSION_DENIED,
/// PERMISSION_RESTRICTED or LOCATION_UNAVAILABLE.
abstract interface class LocationService {
  Future<GeoPoint> currentLocation();

  /// Continuous updates while listened to. Cancelling the subscription stops
  /// the native updates, which saves battery.
  Stream<GeoPoint> updates();
}

class NativeLocationService implements LocationService {
  NativeLocationService({MethodChannel? methods, EventChannel? events})
    : _methods = methods ?? const MethodChannel(NativeChannels.location),
      _events = events ?? const EventChannel(NativeChannels.locationUpdates);

  final MethodChannel _methods;
  final EventChannel _events;

  @override
  Future<GeoPoint> currentLocation() => guardNative(() async {
    final map = await _methods.invokeMapMethod<Object?, Object?>(
      'getCurrentLocation',
    );
    return GeoPoint.fromMap(map!);
  });

  /// `receiveBroadcastStream` starts native updates on the first listener
  /// (Swift `onListen`) and stops them when the last one cancels
  /// (`onCancel`), so disposing the map screen turns GPS off.
  @override
  Stream<GeoPoint> updates() => _events
      .receiveBroadcastStream()
      .map((event) => GeoPoint.fromMap(event as Map<Object?, Object?>))
      .handleError(
        (Object error) => throw nativeExceptionFrom(error),
        test: (error) => error is PlatformException,
      );
}

/// Stand-in for the Android preview and tests: a fixed point in central
/// Kathmandu, so "sort by distance" and the map have something to show.
class FixedLocationService implements LocationService {
  const FixedLocationService([this.point = const GeoPoint(27.7090, 85.3150)]);

  final GeoPoint point;

  @override
  Future<GeoPoint> currentLocation() async => point;

  @override
  Stream<GeoPoint> updates() => Stream.value(point);
}
