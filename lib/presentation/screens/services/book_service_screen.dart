import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/connectivity/connectivity_service.dart';
import '../../../core/errors/app_exception.dart';
import '../../../data/models/service.dart';
import '../../../data/repositories/booking_repository.dart';
import '../../../data/repositories/service_repository.dart';
import '../../formatters.dart';
import '../../router/routes.dart';
import '../../state/booking_form_controller.dart';
import '../../theme/app_theme.dart';
import '../../widgets/state_views.dart';

/// Pick a day and an available slot, add notes, confirm.
class BookServiceScreen extends StatelessWidget {
  const BookServiceScreen({super.key, required this.serviceId, this.service});

  final String serviceId;

  /// Passed from the detail screen when available, for the header.
  final ServiceItem? service;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => BookingFormController(
      services: context.read<ServiceRepository>(),
      bookings: context.read<BookingRepository>(),
      serviceId: serviceId,
    )..loadSlots(),
    child: _BookServiceView(service: service),
  );
}

class _BookServiceView extends StatefulWidget {
  const _BookServiceView({required this.service});

  final ServiceItem? service;

  @override
  State<_BookServiceView> createState() => _BookServiceViewState();
}

class _BookServiceViewState extends State<_BookServiceView> {
  final _notes = TextEditingController();

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final form = context.read<BookingFormController>();
    final slot = form.selectedSlot;
    if (slot == null) return;
    final service = widget.service;

    final confirmed = await showAdaptiveDialog<bool>(
      context: context,
      builder: (context) => AlertDialog.adaptive(
        title: const Text('Confirm booking'),
        content: Text(
          [
            if (service != null) service.name,
            '${Format.dayLong(slot.start)}, '
                '${Format.timeRange(slot.start, slot.end)}',
            if (service != null) Format.price(service.price),
          ].join('\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Book'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final booking = await form.submit(notes: _notes.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Booking requested. We will confirm it shortly.'),
        ),
      );
      context.go(Routes.bookingDetail(booking.id), extra: true);
    } on AppException catch (e) {
      if (mounted) showErrorSnackBar(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final form = context.watch<BookingFormController>();
    final online = context.select<ConnectivityService, bool>((c) => c.isOnline);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(widget.service?.name ?? 'Book a slot')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: [
          _sectionTitle(context, 'Pick a day'),
          SizedBox(
            height: 84,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: form.selectableDates.length,
              separatorBuilder: (context, index) => Gaps.sm,
              itemBuilder: (context, index) {
                final date = form.selectableDates[index];
                return _DayTile(
                  date: date,
                  selected: DateUtils.isSameDay(date, form.selectedDate),
                  onTap: () => form.selectDate(date),
                );
              },
            ),
          ),
          Gaps.lg,
          _sectionTitle(context, 'Pick a time'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _SlotPicker(form: form),
          ),
          Gaps.lg,
          _sectionTitle(context, 'Notes for the provider (optional)'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _notes,
              maxLength: 500,
              maxLines: 3,
              minLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Gate code, parking, what needs fixing…',
              ),
            ),
          ),
          if (!online)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'You are offline. Connect to the internet to book.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: FilledButton(
            onPressed: form.canSubmit && online ? _confirm : null,
            child: form.isSubmitting
                ? const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : Text(
                    form.selectedSlot == null
                        ? 'Select a time slot'
                        : 'Book ${Format.time(form.selectedSlot!.start)}',
                  ),
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

class _DayTile extends StatelessWidget {
  const _DayTile({
    required this.date,
    required this.selected,
    required this.onTap,
  });

  final DateTime date;
  final bool selected;
  final VoidCallback onTap;

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = selected ? scheme.primary : scheme.surfaceContainerHigh;
    final foreground = selected ? scheme.onPrimary : scheme.onSurface;
    return Semantics(
      label: Format.dayLong(date),
      selected: selected,
      button: true,
      excludeSemantics: true,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: SizedBox(
            width: 64,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _weekdays[date.weekday - 1],
                  style: TextStyle(color: foreground),
                ),
                Text(
                  '${date.day}',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(color: foreground),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SlotPicker extends StatelessWidget {
  const _SlotPicker({required this.form});

  final BookingFormController form;

  @override
  Widget build(BuildContext context) {
    if (form.isLoadingSlots) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: LoadingView(label: 'Loading time slots'),
      );
    }
    final error = form.slotsError;
    if (error != null) {
      return Column(
        children: [
          Text(error.message, textAlign: TextAlign.center),
          TextButton(onPressed: form.loadSlots, child: const Text('Retry')),
        ],
      );
    }
    final available = form.slots.where((s) => s.isAvailable).length;
    if (available == 0) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'No free slots on this day. Try another day.',
          textAlign: TextAlign.center,
        ),
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final slot in form.slots)
          Semantics(
            label: slot.isAvailable
                ? Format.timeRange(slot.start, slot.end)
                : '${Format.time(slot.start)}, already booked',
            excludeSemantics: true,
            child: ChoiceChip(
              label: Text(
                Format.time(slot.start),
                style: slot.isAvailable
                    ? null
                    : const TextStyle(decoration: TextDecoration.lineThrough),
              ),
              selected: form.selectedSlot == slot,
              onSelected: slot.isAvailable
                  ? (_) => form.selectSlot(slot)
                  : null,
            ),
          ),
      ],
    );
  }
}
