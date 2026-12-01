import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/geo.dart';
import '../../../core/native/location_service.dart';
import '../../../core/native/native_call.dart';
import '../../../data/models/service.dart';
import '../../../data/remote/services_api.dart';
import '../../../data/repositories/service_repository.dart';
import '../../formatters.dart';
import '../../router/routes.dart';
import '../../theme/app_theme.dart';
import '../../widgets/offline_banner.dart';
import '../../widgets/provider_map.dart';
import '../../widgets/state_views.dart';

/// A provider and the services it offers, nearest first.
class _NearbyProvider {
  _NearbyProvider(this.provider, this.distanceKm);

  final ServiceProvider provider;
  final double? distanceKm;
  final List<ServiceItem> services = [];
}

/// Map of providers around the user plus a list under (iPhone) or beside
/// (iPad) it.
///
/// Location updates stream from the native module only while this tab is
/// visible: `TickerMode` turns false when another tab is selected or the
/// screen is covered, and the subscription is cancelled, which stops Core
/// Location on the Swift side.
class NearbyScreen extends StatefulWidget {
  const NearbyScreen({super.key, this.selectedProviderId});

  final String? selectedProviderId;

  @override
  State<NearbyScreen> createState() => _NearbyScreenState();
}

class _NearbyScreenState extends State<NearbyScreen> {
  /// Reload distances only after moving this far.
  static const _reloadAfterKm = 0.5;

  List<_NearbyProvider> _providers = const [];
  GeoPoint? _here;
  bool _loading = true;
  AppException? _error;
  AppException? _locationError;
  String? _selectedId;
  StreamSubscription<GeoPoint>? _updates;
  final _tileKeys = <String, GlobalKey>{};

  LocationService get _location => context.read<LocationService>();

  @override
  void initState() {
    super.initState();
    _selectedId = widget.selectedProviderId;
    unawaited(_load());
  }

  @override
  void didUpdateWidget(NearbyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedProviderId != oldWidget.selectedProviderId &&
        widget.selectedProviderId != null) {
      _select(widget.selectedProviderId!);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    TickerMode.valuesOf(context).enabled ? _startUpdates() : _stopUpdates();
  }

  @override
  void dispose() {
    _stopUpdates();
    super.dispose();
  }

  void _startUpdates() {
    if (_updates != null) return;
    _updates = _location.updates().listen(
      (point) {
        final previous = _here;
        _here = point;
        final moved =
            previous == null ||
            haversineKm(
                  previous.latitude,
                  previous.longitude,
                  point.latitude,
                  point.longitude,
                ) >
                _reloadAfterKm;
        if (moved && !_loading) unawaited(_load(knownLocation: point));
      },
      onError: (Object error) {
        if (mounted) {
          setState(() => _locationError = nativeExceptionFrom(error));
        }
      },
    );
  }

  void _stopUpdates() {
    unawaited(_updates?.cancel());
    _updates = null;
  }

  Future<void> _load({GeoPoint? knownLocation}) async {
    final services = context.read<ServiceRepository>();
    setState(() {
      _loading = true;
      _error = null;
    });

    GeoPoint? here = knownLocation;
    if (here == null) {
      try {
        here = await _location.currentLocation();
        _locationError = null;
      } on AppException catch (e) {
        // Still show providers, just without distances.
        _locationError = e;
      }
    }
    _here = here ?? _here;

    try {
      final page = await services.fetchPage(
        ServiceQuery(latitude: here?.latitude, longitude: here?.longitude),
        page: 1,
        size: 50,
      );
      if (!mounted) return;
      setState(() => _providers = _groupByProvider(page.items));
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<_NearbyProvider> _groupByProvider(List<ServiceItem> services) {
    final byId = <String, _NearbyProvider>{};
    for (final service in services) {
      byId
          .putIfAbsent(
            service.provider.id,
            () => _NearbyProvider(service.provider, service.distanceKm),
          )
          .services
          .add(service);
    }
    return byId.values.toList();
  }

  void _select(String providerId) {
    setState(() => _selectedId = providerId);
    final key = _tileKeys[providerId];
    final tileContext = key?.currentContext;
    if (tileContext != null) {
      unawaited(
        Scrollable.ensureVisible(
          tileContext,
          duration: const Duration(milliseconds: 250),
          alignment: 0.1,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Nearby'),
      actions: [
        IconButton(
          tooltip: 'Refresh nearby providers',
          icon: const Icon(Icons.my_location_rounded),
          onPressed: _loading ? null : _load,
        ),
      ],
    ),
    body: Column(
      children: [
        const OfflineBanner(),
        if (_locationError != null)
          _LocationNotice(error: _locationError!, onRetry: _load),
        Expanded(child: _buildContent()),
      ],
    ),
  );

  Widget _buildContent() {
    if (_loading && _providers.isEmpty) {
      return const LoadingView(label: 'Finding providers near you');
    }
    if (_error != null && _providers.isEmpty) {
      return ErrorView(error: _error!, onRetry: _load);
    }
    if (_providers.isEmpty) {
      return const EmptyView(
        icon: Icons.location_off_outlined,
        title: 'No providers nearby',
      );
    }

    final map = ProviderMap(
      pins: [
        for (final p in _providers)
          MapPin(
            id: p.provider.id,
            title: p.provider.name,
            subtitle: p.distanceKm == null
                ? p.provider.address
                : '${Format.distance(p.distanceKm!)} · ${p.provider.address}',
            latitude: p.provider.latitude,
            longitude: p.provider.longitude,
          ),
      ],
      selectedId: _selectedId,
      onPinTapped: _select,
    );
    final list = ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _providers.length,
      separatorBuilder: (context, index) => Gaps.sm,
      itemBuilder: (context, index) {
        final item = _providers[index];
        return _ProviderTile(
          key: _tileKeys.putIfAbsent(item.provider.id, GlobalKey.new),
          item: item,
          selected: item.provider.id == _selectedId,
          onTap: () => _select(item.provider.id),
        );
      },
    );

    if (Breakpoints.isExpanded(context)) {
      return Row(
        children: [
          Expanded(child: map),
          const VerticalDivider(width: 1),
          SizedBox(width: 360, child: list),
        ],
      );
    }
    return Column(
      children: [
        Expanded(flex: 5, child: map),
        const Divider(height: 1),
        Expanded(flex: 4, child: list),
      ],
    );
  }
}

class _LocationNotice extends StatelessWidget {
  const _LocationNotice({required this.error, required this.onRetry});

  final AppException error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.tertiaryContainer,
      child: ListTile(
        leading: Icon(
          Icons.location_disabled_rounded,
          color: scheme.onTertiaryContainer,
        ),
        title: Text(
          error.message,
          style: TextStyle(color: scheme.onTertiaryContainer),
        ),
        subtitle: Text(
          'Showing providers without distance.',
          style: TextStyle(color: scheme.onTertiaryContainer),
        ),
        trailing: TextButton(onPressed: onRetry, child: const Text('Retry')),
      ),
    );
  }
}

class _ProviderTile extends StatelessWidget {
  const _ProviderTile({
    super.key,
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NearbyProvider item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final distance = item.distanceKm;
    return Card(
      color: selected ? theme.colorScheme.secondaryContainer : null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.provider.name,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  if (distance != null)
                    Text(
                      Format.distance(distance),
                      style: theme.textTheme.labelLarge,
                    ),
                ],
              ),
              Text(
                item.provider.address,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Gaps.sm,
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final service in item.services)
                    ActionChip(
                      label: Text(service.name),
                      onPressed: () =>
                          context.go(Routes.serviceDetail(service.id)),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
