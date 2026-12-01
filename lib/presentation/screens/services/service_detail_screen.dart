import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/connectivity/connectivity_service.dart';
import '../../../core/errors/app_exception.dart';
import '../../../data/models/service.dart';
import '../../../data/repositories/service_repository.dart';
import '../../formatters.dart';
import '../../router/routes.dart';
import '../../state/services_controller.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_network_image.dart';
import '../../widgets/state_views.dart';

class ServiceDetailScreen extends StatefulWidget {
  const ServiceDetailScreen({super.key, required this.serviceId});

  final String serviceId;

  @override
  State<ServiceDetailScreen> createState() => _ServiceDetailScreenState();
}

class _ServiceDetailScreenState extends State<ServiceDetailScreen> {
  ServiceItem? _service;
  AppException? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    // Show the list's copy straight away, then refresh from the server.
    final fromList = context.read<ServicesController>().items.where(
      (s) => s.id == widget.serviceId,
    );
    _service = fromList.isEmpty ? null : fromList.first;
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final service = await context.read<ServiceRepository>().getService(
        widget.serviceId,
      );
      if (mounted) setState(() => _service = service);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = _service;
    final error = _error;
    return Scaffold(
      appBar: AppBar(title: Text(service?.name ?? 'Service')),
      body: switch ((service, error)) {
        (null, final AppException e) => ErrorView(error: e, onRetry: _load),
        (null, _) => const LoadingView(label: 'Loading service'),
        (final ServiceItem s, _) => _Details(service: s, refreshing: _loading),
      },
      bottomNavigationBar: service == null ? null : _BookBar(service: service),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.service, required this.refreshing});

  final ServiceItem service;
  final bool refreshing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final distance = service.distanceKm;
    return LayoutBuilder(
      builder: (context, constraints) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (refreshing) const LinearProgressIndicator(),
          AppNetworkImage(
            url: service.imageUrl,
            width: constraints.maxWidth - 32,
            height: 200,
            borderRadius: 16,
          ),
          Gaps.md,
          Text(service.name, style: theme.textTheme.headlineSmall),
          Gaps.xs,
          Text(
            service.category,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          Gaps.md,
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(
                avatar: const Icon(Icons.payments_outlined, size: 18),
                label: Text(Format.price(service.price)),
              ),
              Chip(
                avatar: const Icon(Icons.schedule_rounded, size: 18),
                label: Text(Format.duration(service.durationMinutes)),
              ),
              Chip(
                avatar: const Icon(Icons.star_rounded, size: 18),
                label: Text('${service.rating.toStringAsFixed(1)} rating'),
              ),
            ],
          ),
          Gaps.md,
          _AvailabilityRow(isActive: service.isActive),
          Gaps.lg,
          Text('About', style: theme.textTheme.titleMedium),
          Gaps.sm,
          Text(service.description, style: theme.textTheme.bodyLarge),
          Gaps.lg,
          Text('Provider', style: theme.textTheme.titleMedium),
          Gaps.sm,
          Card(
            child: ListTile(
              leading: const Icon(Icons.storefront_outlined),
              title: Text(service.provider.name),
              subtitle: Text(
                [
                  service.provider.address,
                  if (distance != null) '${Format.distance(distance)} away',
                ].join(' · '),
              ),
              trailing: IconButton(
                tooltip: 'Show ${service.provider.name} on the map',
                icon: const Icon(Icons.map_outlined),
                onPressed: () => context.go(
                  '${Routes.nearby}?provider=${service.provider.id}',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AvailabilityRow extends StatelessWidget {
  const _AvailabilityRow({required this.isActive});

  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = isActive ? scheme.primary : scheme.error;
    return Row(
      children: [
        Icon(
          isActive ? Icons.event_available_rounded : Icons.event_busy_rounded,
          color: color,
        ),
        Gaps.sm,
        Expanded(
          child: Text(
            isActive
                ? 'Available. Slots from 9 AM to 5 PM, up to 14 days ahead.'
                : 'This service is not taking bookings right now.',
            style: TextStyle(color: color),
          ),
        ),
      ],
    );
  }
}

class _BookBar extends StatelessWidget {
  const _BookBar({required this.service});

  final ServiceItem service;

  @override
  Widget build(BuildContext context) {
    final online = context.select<ConnectivityService, bool>((c) => c.isOnline);
    final canBook = service.isActive && online;
    final hint = !service.isActive
        ? 'Unavailable'
        : !online
        ? 'Connect to book'
        : null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: FilledButton.icon(
          onPressed: canBook
              ? () => context.go(Routes.bookService(service.id), extra: service)
              : null,
          icon: const Icon(Icons.event_rounded),
          label: Text(hint ?? 'Book a slot'),
        ),
      ),
    );
  }
}
