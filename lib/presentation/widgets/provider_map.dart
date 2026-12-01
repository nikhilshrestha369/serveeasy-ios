import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:serveeasy_native/serveeasy_native.dart';

/// One provider pin.
@immutable
class MapPin {
  const MapPin({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.latitude,
    required this.longitude,
  });

  final String id;
  final String title;
  final String subtitle;
  final double latitude;
  final double longitude;

  Map<String, Object> toMap() => {
    'id': id,
    'title': title,
    'subtitle': subtitle,
    'lat': latitude,
    'lng': longitude,
  };
}

/// Provider map.
///
/// iOS: a native `MKMapView` written in Swift, embedded with `UiKitView`.
/// Pins go to Swift as creation params and later through `update`; pin taps
/// come back as `pinTapped`. Each map instance talks on its own channel.
///
/// Other platforms (the Android preview): a simple schematic so the screen
/// still works. The brief requires the native map on iOS only.
class ProviderMap extends StatefulWidget {
  const ProviderMap({
    super.key,
    required this.pins,
    required this.onPinTapped,
    this.selectedId,
  });

  final List<MapPin> pins;
  final String? selectedId;
  final ValueChanged<String> onPinTapped;

  @override
  State<ProviderMap> createState() => _ProviderMapState();
}

class _ProviderMapState extends State<ProviderMap> {
  MethodChannel? _channel;

  Map<String, Object?> get _params => {
    'pins': [for (final pin in widget.pins) pin.toMap()],
    'selectedId': widget.selectedId,
  };

  @override
  void didUpdateWidget(ProviderMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(
          oldWidget.pins.map((p) => p.id).toList(),
          widget.pins.map((p) => p.id).toList(),
        ) ||
        oldWidget.selectedId != widget.selectedId) {
      unawaited(_channel?.invokeMethod<void>('update', _params));
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  void _onCreated(int viewId) {
    _channel = MethodChannel(NativeChannels.providerMap(viewId))
      ..setMethodCallHandler((call) async {
        if (call.method == 'pinTapped') {
          final args = call.arguments as Map<Object?, Object?>;
          widget.onPinTapped(args['id']! as String);
        }
      });
  }

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return Semantics(
        label: 'Map of ${widget.pins.length} nearby providers',
        child: UiKitView(
          viewType: NativeChannels.providerMapViewType,
          creationParams: _params,
          creationParamsCodec: const StandardMessageCodec(),
          onPlatformViewCreated: _onCreated,
          // Let the map, not Flutter, handle pans and pinches.
          gestureRecognizers: const {
            Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
          },
        ),
      );
    }
    return _SchematicMap(
      pins: widget.pins,
      selectedId: widget.selectedId,
      onPinTapped: widget.onPinTapped,
    );
  }
}

/// Non-iOS stand-in: pins placed by latitude/longitude inside their bounds.
class _SchematicMap extends StatelessWidget {
  const _SchematicMap({
    required this.pins,
    required this.selectedId,
    required this.onPinTapped,
  });

  final List<MapPin> pins;
  final String? selectedId;
  final ValueChanged<String> onPinTapped;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (pins.isEmpty) return ColoredBox(color: scheme.surfaceContainer);

    final lats = pins.map((p) => p.latitude);
    final lngs = pins.map((p) => p.longitude);
    final minLat = lats.reduce((a, b) => a < b ? a : b);
    final maxLat = lats.reduce((a, b) => a > b ? a : b);
    final minLng = lngs.reduce((a, b) => a < b ? a : b);
    final maxLng = lngs.reduce((a, b) => a > b ? a : b);
    double norm(double v, double lo, double hi) =>
        hi - lo < 1e-9 ? 0.5 : (v - lo) / (hi - lo);

    return ColoredBox(
      color: scheme.surfaceContainer,
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          children: [
            Positioned(
              left: 8,
              bottom: 8,
              child: Text(
                'Schematic map (MapKit on iOS)',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
            for (final pin in pins)
              Positioned(
                left:
                    24 +
                    norm(pin.longitude, minLng, maxLng) * (box.maxWidth - 72),
                top:
                    16 +
                    (1 - norm(pin.latitude, minLat, maxLat)) *
                        (box.maxHeight - 64),
                child: IconButton(
                  tooltip: pin.title,
                  onPressed: () => onPinTapped(pin.id),
                  icon: Icon(
                    Icons.location_on_rounded,
                    size: pin.id == selectedId ? 40 : 30,
                    color: pin.id == selectedId
                        ? scheme.tertiary
                        : scheme.primary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
