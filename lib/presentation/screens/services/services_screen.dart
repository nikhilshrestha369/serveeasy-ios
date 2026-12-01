import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/native/location_service.dart';
import '../../../domain/service_categories.dart';
import '../../router/routes.dart';
import '../../state/services_controller.dart';
import '../../theme/app_theme.dart';
import '../../widgets/list_detail_layout.dart';
import '../../widgets/offline_banner.dart';
import '../../widgets/state_views.dart';
import 'service_card.dart';
import 'service_detail_screen.dart';

/// Services tab. iPhone: the list (detail is pushed on top).
/// iPad: list and detail side by side.
class ServicesScreen extends StatelessWidget {
  const ServicesScreen({super.key, this.selectedId});

  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    if (!Breakpoints.isExpanded(context)) {
      return const ServicesListPane();
    }
    final id = selectedId;
    return ListDetailLayout(
      list: ServicesListPane(selectedId: id),
      detail: id == null
          ? const DetailPlaceholder(
              icon: Icons.home_repair_service_outlined,
              text: 'Select a service',
            )
          : ServiceDetailScreen(key: ValueKey(id), serviceId: id),
    );
  }
}

class ServicesListPane extends StatefulWidget {
  const ServicesListPane({super.key, this.selectedId});

  final String? selectedId;

  @override
  State<ServicesListPane> createState() => _ServicesListPaneState();
}

class _ServicesListPaneState extends State<ServicesListPane> {
  final _scroll = ScrollController();
  late final TextEditingController _search;
  bool _locating = false;

  ServicesController get _controller => context.read<ServicesController>();

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(text: _controller.query.search);
    _scroll.addListener(_onScroll);
    // After the first frame: loading notifies listeners, which is not
    // allowed while the tree is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_controller.hasLoaded && !_controller.isLoading) {
        unawaited(_controller.loadFirstPage());
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  /// Infinite scroll: fetch the next page when ~2 cards from the end.
  void _onScroll() {
    if (_scroll.position.extentAfter < 300) {
      unawaited(_controller.loadMore());
    }
  }

  Future<void> _toggleNearest(bool on) async {
    if (!on) {
      _controller.clearDistanceSort();
      return;
    }
    setState(() => _locating = true);
    try {
      final here = await context.read<LocationService>().currentLocation();
      _controller.sortByDistanceFrom(here.latitude, here.longitude);
    } on AppException catch (e) {
      if (mounted) showErrorSnackBar(context, e);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _editPriceRange() async {
    final query = _controller.query;
    final result = await showModalBottomSheet<RangeValues?>(
      context: context,
      showDragHandle: true,
      builder: (context) => _PriceRangeSheet(
        initial: RangeValues(
          query.minPrice ?? _PriceRangeSheet.min,
          query.maxPrice ?? _PriceRangeSheet.max,
        ),
      ),
    );
    if (result == null) return;
    final isFullRange =
        result.start <= _PriceRangeSheet.min &&
        result.end >= _PriceRangeSheet.max;
    _controller.setPriceRange(
      isFullRange ? null : result.start,
      isFullRange ? null : result.end,
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ServicesController>();
    final query = controller.query;
    final hasPriceFilter = query.minPrice != null || query.maxPrice != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Services'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(116),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SearchBar(
                  controller: _search,
                  hintText: 'Search services',
                  leading: const Icon(Icons.search_rounded),
                  elevation: const WidgetStatePropertyAll(0),
                  onChanged: controller.search,
                  trailing: [
                    if (_search.text.isNotEmpty)
                      IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _search.clear();
                          controller.search('');
                          setState(() {});
                        },
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    FilterChip(
                      avatar: _locating
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.near_me_outlined, size: 18),
                      label: const Text('Nearest first'),
                      selected: query.sortsByDistance,
                      onSelected: _locating ? null : _toggleNearest,
                    ),
                    Gaps.sm,
                    FilterChip(
                      avatar: const Icon(Icons.payments_outlined, size: 18),
                      label: Text(hasPriceFilter ? 'Price set' : 'Price'),
                      selected: hasPriceFilter,
                      onSelected: (_) => _editPriceRange(),
                    ),
                    Gaps.sm,
                    for (final category in serviceCategories) ...[
                      ChoiceChip(
                        label: Text(category),
                        selected: query.category == category,
                        onSelected: (on) =>
                            controller.setCategory(on ? category : null),
                      ),
                      Gaps.sm,
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          const OfflineBanner(),
          Expanded(child: _buildBody(controller)),
        ],
      ),
    );
  }

  Widget _buildBody(ServicesController controller) {
    final notLoadedYet = !controller.hasLoaded && controller.error == null;
    if ((controller.isLoading || notLoadedYet) && controller.items.isEmpty) {
      return const LoadingView(label: 'Loading services');
    }
    final error = controller.error;
    if (error != null && controller.items.isEmpty) {
      return ErrorView(error: error, onRetry: controller.loadFirstPage);
    }
    if (controller.isEmpty) {
      return EmptyView(
        icon: Icons.search_off_rounded,
        title: 'No services found',
        message: 'Try another search or clear the filters.',
        actionLabel: 'Clear filters',
        onAction: () {
          _search.clear();
          controller
            ..search('')
            ..setCategory(null)
            ..setPriceRange(null, null);
        },
      );
    }

    final items = controller.items;
    final showFooter =
        controller.hasMore ||
        controller.isLoadingMore ||
        controller.loadMoreError != null;

    return RefreshIndicator.adaptive(
      onRefresh: controller.refresh,
      child: ListView.separated(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: items.length + (showFooter ? 1 : 0),
        separatorBuilder: (context, index) => Gaps.sm,
        itemBuilder: (context, index) {
          if (index == items.length) {
            return _ListFooter(controller: controller);
          }
          final service = items[index];
          return ServiceCard(
            service: service,
            selected: service.id == widget.selectedId,
            onTap: () => context.go(Routes.serviceDetail(service.id)),
          );
        },
      ),
    );
  }
}

class _ListFooter extends StatelessWidget {
  const _ListFooter({required this.controller});

  final ServicesController controller;

  @override
  Widget build(BuildContext context) {
    final error = controller.loadMoreError;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: error != null
            ? TextButton.icon(
                onPressed: controller.loadMore,
                icon: const Icon(Icons.refresh_rounded),
                label: Text('${error.message} Tap to retry.'),
              )
            : const CircularProgressIndicator.adaptive(),
      ),
    );
  }
}

class _PriceRangeSheet extends StatefulWidget {
  const _PriceRangeSheet({required this.initial});

  static const min = 0.0;
  static const max = 15000.0;

  final RangeValues initial;

  @override
  State<_PriceRangeSheet> createState() => _PriceRangeSheetState();
}

class _PriceRangeSheetState extends State<_PriceRangeSheet> {
  late RangeValues _values = widget.initial;

  String _label(double v) => 'Rs. ${v.round()}';

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Price range', style: Theme.of(context).textTheme.titleLarge),
          Gaps.sm,
          Text('${_label(_values.start)} – ${_label(_values.end)}'),
          RangeSlider(
            values: _values,
            min: _PriceRangeSheet.min,
            max: _PriceRangeSheet.max,
            divisions: 30,
            labels: RangeLabels(_label(_values.start), _label(_values.end)),
            onChanged: (v) => setState(() => _values = v),
          ),
          Gaps.md,
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(
                    context,
                    const RangeValues(
                      _PriceRangeSheet.min,
                      _PriceRangeSheet.max,
                    ),
                  ),
                  child: const Text('Clear'),
                ),
              ),
              Gaps.md,
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, _values),
                  child: const Text('Apply'),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
