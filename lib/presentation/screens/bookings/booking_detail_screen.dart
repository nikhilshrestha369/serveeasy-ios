import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/connectivity/connectivity_service.dart';
import '../../../core/errors/app_exception.dart';
import '../../../data/models/booking.dart';
import '../../../data/repositories/booking_repository.dart';
import '../../../domain/booking_status.dart';
import '../../formatters.dart';
import '../../state/booking_detail_controller.dart';
import '../../theme/app_theme.dart';
import '../../widgets/state_views.dart';
import '../../widgets/status_chip.dart';

/// Booking detail with a live status timeline.
///
/// The controller is created here and disposed with the screen, so its
/// subscription to live updates ends when the screen closes.
class BookingDetailScreen extends StatelessWidget {
  const BookingDetailScreen({super.key, required this.bookingId, this.onShown});

  final String bookingId;

  /// Called once after the first frame with this screen's context (used to
  /// ask for notification permission right after the first booking).
  final void Function(BuildContext context)? onShown;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) =>
        BookingDetailController(context.read<BookingRepository>(), bookingId)
          ..load(),
    child: _BookingDetailView(onShown: onShown),
  );
}

class _BookingDetailView extends StatefulWidget {
  const _BookingDetailView({this.onShown});

  final void Function(BuildContext context)? onShown;

  @override
  State<_BookingDetailView> createState() => _BookingDetailViewState();
}

class _BookingDetailViewState extends State<_BookingDetailView> {
  @override
  void initState() {
    super.initState();
    final onShown = widget.onShown;
    if (onShown != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) onShown(context);
      });
    }
  }

  Future<void> _cancel(BookingDetailController controller) async {
    final confirmed = await showAdaptiveDialog<bool>(
      context: context,
      builder: (context) => AlertDialog.adaptive(
        title: const Text('Cancel this booking?'),
        content: const Text('The provider will be told and the slot freed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep booking'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel booking'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await controller.cancel();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Booking cancelled.')));
      }
    } on AppException catch (e) {
      if (mounted) showErrorSnackBar(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<BookingDetailController>();
    final booking = controller.booking;
    final error = controller.error;
    final online = context.select<ConnectivityService, bool>((c) => c.isOnline);

    return Scaffold(
      appBar: AppBar(title: const Text('Booking')),
      body: switch ((booking, error)) {
        (null, final AppException e) => ErrorView(
          error: e,
          onRetry: controller.load,
        ),
        (null, _) => const LoadingView(label: 'Loading booking'),
        (final Booking b, _) => RefreshIndicator.adaptive(
          onRefresh: controller.load,
          child: _BookingDetails(booking: b),
        ),
      },
      // Only offered when the status allows it (PENDING or CONFIRMED).
      bottomNavigationBar: booking != null && booking.canCancel
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: online && !controller.isCancelling
                      ? () => _cancel(controller)
                      : null,
                  icon: controller.isCancelling
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.cancel_outlined),
                  label: Text(online ? 'Cancel booking' : 'Connect to cancel'),
                ),
              ),
            )
          : null,
    );
  }
}

class _BookingDetails extends StatelessWidget {
  const _BookingDetails({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                booking.serviceName,
                style: theme.textTheme.headlineSmall,
              ),
            ),
            Gaps.sm,
            StatusChip(status: booking.status),
          ],
        ),
        Gaps.xs,
        Text(
          booking.providerName,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Gaps.lg,
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.event_rounded),
                title: Text(Format.dayLong(booking.slotStart)),
                subtitle: Text(
                  Format.timeRange(booking.slotStart, booking.slotEnd),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.payments_outlined),
                title: Text(Format.price(booking.price)),
                subtitle: const Text('Pay the provider after the service'),
              ),
              if (booking.notes != null)
                ListTile(
                  leading: const Icon(Icons.notes_rounded),
                  title: const Text('Your notes'),
                  subtitle: Text(booking.notes!),
                ),
              ListTile(
                leading: const Icon(Icons.tag_rounded),
                title: const Text('Booking ID'),
                subtitle: SelectableText(booking.id),
              ),
            ],
          ),
        ),
        Gaps.lg,
        Semantics(
          header: true,
          child: Text('Status', style: theme.textTheme.titleMedium),
        ),
        Gaps.sm,
        StatusTimeline(booking: booking),
      ],
    );
  }
}

/// Vertical timeline: the steps that happened (with times) and, for an open
/// booking, the steps still to come.
class StatusTimeline extends StatelessWidget {
  const StatusTimeline({super.key, required this.booking});

  final Booking booking;

  static const _happyPath = [
    BookingStatus.pending,
    BookingStatus.confirmed,
    BookingStatus.inProgress,
    BookingStatus.completed,
  ];

  @override
  Widget build(BuildContext context) {
    final done = booking.history;
    final reached = done.map((h) => h.status).toSet();
    final upcoming = booking.status.isTerminal
        ? const <BookingStatus>[]
        : _happyPath.where((s) => !reached.contains(s)).toList();

    final steps = [
      for (final change in done)
        (change.status, Format.timestamp(change.at), true),
      for (final status in upcoming) (status, null, false),
    ];

    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          _TimelineStep(
            status: steps[i].$1,
            time: steps[i].$2,
            reached: steps[i].$3,
            isLast: i == steps.length - 1,
          ),
      ],
    );
  }
}

class _TimelineStep extends StatelessWidget {
  const _TimelineStep({
    required this.status,
    required this.time,
    required this.reached,
    required this.isLast,
  });

  final BookingStatus status;
  final String? time;
  final bool reached;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = status == BookingStatus.cancelled
        ? scheme.error
        : reached
        ? scheme.primary
        : scheme.outlineVariant;
    return Semantics(
      label: reached
          ? '${status.label} at $time'
          : '${status.label}, not yet reached',
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 28,
              child: Column(
                children: [
                  Icon(
                    reached
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: color,
                    size: 22,
                  ),
                  if (!isLast)
                    Expanded(child: Container(width: 2, color: color)),
                ],
              ),
            ),
            Gaps.sm,
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      status.label,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: reached ? null : scheme.onSurfaceVariant,
                      ),
                    ),
                    if (time != null)
                      Text(time!, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
