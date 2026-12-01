import 'package:flutter/material.dart';

import '../../../data/models/service.dart';
import '../../formatters.dart';
import '../../widgets/app_network_image.dart';

/// One row of the service list.
class ServiceCard extends StatelessWidget {
  const ServiceCard({
    super.key,
    required this.service,
    required this.onTap,
    this.selected = false,
  });

  final ServiceItem service;
  final VoidCallback onTap;

  /// Highlighted when shown in the iPad detail pane.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final distance = service.distanceKm;

    // One readable sentence for VoiceOver instead of many fragments.
    final semanticsLabel = [
      service.name,
      'by ${service.provider.name}',
      Format.price(service.price),
      Format.duration(service.durationMinutes),
      'rated ${service.rating.toStringAsFixed(1)}',
      if (distance != null) '${Format.distance(distance)} away',
      if (!service.isActive) 'currently unavailable',
    ].join(', ');

    return Semantics(
      label: semanticsLabel,
      button: true,
      selected: selected,
      excludeSemantics: true,
      child: Card(
        color: selected ? scheme.secondaryContainer : null,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Opacity(
            opacity: service.isActive ? 1 : 0.55,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppNetworkImage(url: service.imageUrl, width: 84, height: 84),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          service.name,
                          style: theme.textTheme.titleMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${service.provider.name} · ${service.category}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              Format.price(service.price),
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: scheme.primary,
                              ),
                            ),
                            _Meta(
                              icon: Icons.schedule_rounded,
                              text: Format.duration(service.durationMinutes),
                            ),
                            _Meta(
                              icon: Icons.star_rounded,
                              text: service.rating.toStringAsFixed(1),
                            ),
                            if (distance != null)
                              _Meta(
                                icon: Icons.near_me_rounded,
                                text: Format.distance(distance),
                              ),
                          ],
                        ),
                        if (!service.isActive) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Currently unavailable',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.error,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 2),
        Text(
          text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
        ),
      ],
    );
  }
}
