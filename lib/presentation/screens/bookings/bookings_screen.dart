import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../data/models/booking.dart';
import '../../../data/remote/booking_socket.dart';
import '../../../data/repositories/booking_repository.dart';
import '../../../domain/booking_status.dart';
import '../../formatters.dart';
import '../../router/routes.dart';
import '../../state/bookings_controller.dart';
import '../../theme/app_theme.dart';
import '../../widgets/list_detail_layout.dart';
import '../../widgets/offline_banner.dart';
import '../../widgets/state_views.dart';
import '../../widgets/status_chip.dart';
import 'booking_detail_screen.dart';

/// "My bookings" tab. iPhone: tabs + list. iPad: list and detail side by side.
class BookingsScreen extends StatelessWidget {
  const BookingsScreen({super.key, this.selectedId});

  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    if (!Breakpoints.isExpanded(context)) {
      return const BookingsListPane();
    }
    final id = selectedId;
    return ListDetailLayout(
      list: BookingsListPane(selectedId: id),
      detail: id == null
          ? const DetailPlaceholder(
              icon: Icons.event_note_outlined,
              text: 'Select a booking',
            )
          : BookingDetailScreen(key: ValueKey(id), bookingId: id),
    );
  }
}

class BookingsListPane extends StatelessWidget {
  const BookingsListPane({super.key, this.selectedId});

  final String? selectedId;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: BookingTab.values.length,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('My bookings'),
        actions: const [_LiveIndicator(), SizedBox(width: 8)],
        bottom: TabBar(
          tabs: [for (final tab in BookingTab.values) Tab(text: tab.label)],
        ),
      ),
      body: Column(
        children: [
          const OfflineBanner(),
          Expanded(
            child: TabBarView(
              children: [
                for (final tab in BookingTab.values)
                  _BookingTabView(tab: tab, selectedId: selectedId),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Shows whether the live-status socket is connected.
class _LiveIndicator extends StatelessWidget {
  const _LiveIndicator();

  @override
  Widget build(BuildContext context) {
    final repository = context.read<BookingRepository>();
    return StreamBuilder<SocketStatus>(
      stream: repository.liveStatusChanges,
      initialData: repository.liveStatus,
      builder: (context, snapshot) {
        final scheme = Theme.of(context).colorScheme;
        final (label, color) = switch (snapshot.data) {
          SocketStatus.connected => ('Live', scheme.primary),
          SocketStatus.connecting ||
          SocketStatus.reconnecting => ('Reconnecting', scheme.tertiary),
          _ => ('Offline', scheme.outline),
        };
        return Semantics(
          label: 'Live updates: $label',
          excludeSemantics: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.circle, size: 10, color: color),
              const SizedBox(width: 4),
              Text(label, style: TextStyle(color: color)),
            ],
          ),
        );
      },
    );
  }
}

class _BookingTabView extends StatefulWidget {
  const _BookingTabView({required this.tab, required this.selectedId});

  final BookingTab tab;
  final String? selectedId;

  @override
  State<_BookingTabView> createState() => _BookingTabViewState();
}

class _BookingTabViewState extends State<_BookingTabView>
    with AutomaticKeepAliveClientMixin {
  final _scroll = ScrollController();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    // Start loading after the first frame: loading notifies listeners, which
    // is not allowed while the widget tree is still being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(context.read<BookingsController>().load(widget.tab));
      }
    });
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 300) {
        unawaited(context.read<BookingsController>().loadMore(widget.tab));
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final controller = context.watch<BookingsController>();
    final state = controller.tab(widget.tab);

    final notLoadedYet = !state.hasLoaded && state.error == null;
    if ((state.isLoading || notLoadedYet) && state.items.isEmpty) {
      return const LoadingView(label: 'Loading bookings');
    }
    final error = state.error;
    if (error != null && state.items.isEmpty) {
      return ErrorView(
        error: error,
        onRetry: () => controller.refresh(widget.tab),
      );
    }
    if (state.isEmpty) {
      return RefreshIndicator.adaptive(
        onRefresh: () => controller.refresh(widget.tab),
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: constraints.maxHeight,
              child: _emptyFor(context, widget.tab),
            ),
          ),
        ),
      );
    }

    return RefreshIndicator.adaptive(
      onRefresh: () => controller.refresh(widget.tab),
      child: ListView.separated(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: state.items.length + (state.isLoadingMore ? 1 : 0),
        separatorBuilder: (context, index) => Gaps.sm,
        itemBuilder: (context, index) {
          if (index == state.items.length) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator.adaptive()),
            );
          }
          final booking = state.items[index];
          return BookingCard(
            booking: booking,
            selected: booking.id == widget.selectedId,
            onTap: () => context.go(Routes.bookingDetail(booking.id)),
          );
        },
      ),
    );
  }

  Widget _emptyFor(BuildContext context, BookingTab tab) => switch (tab) {
    BookingTab.upcoming => EmptyView(
      icon: Icons.event_available_outlined,
      title: 'No upcoming bookings',
      message: 'Book a service and it will show up here.',
      actionLabel: 'Browse services',
      onAction: () => context.go(Routes.services),
    ),
    BookingTab.completed => const EmptyView(
      icon: Icons.task_alt_rounded,
      title: 'No completed bookings yet',
    ),
    BookingTab.cancelled => const EmptyView(
      icon: Icons.event_busy_outlined,
      title: 'No cancelled bookings',
    ),
  };
}

class BookingCard extends StatelessWidget {
  const BookingCard({
    super.key,
    required this.booking,
    required this.onTap,
    this.selected = false,
  });

  final Booking booking;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label:
          '${booking.serviceName}, ${booking.status.label}, '
          '${Format.dayLong(booking.slotStart)} at '
          '${Format.time(booking.slotStart)}',
      excludeSemantics: true,
      child: Card(
        color: selected ? scheme.secondaryContainer : null,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        booking.serviceName,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    Gaps.sm,
                    StatusChip(status: booking.status),
                  ],
                ),
                Gaps.xs,
                Text(
                  booking.providerName,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Gaps.sm,
                Row(
                  children: [
                    Icon(
                      Icons.event_rounded,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${Format.day(booking.slotStart)} · '
                        '${Format.timeRange(booking.slotStart, booking.slotEnd)}',
                      ),
                    ),
                    Text(
                      Format.price(booking.price),
                      style: theme.textTheme.titleSmall,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
