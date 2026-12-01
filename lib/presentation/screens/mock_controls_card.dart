import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/connectivity/connectivity_service.dart';
import '../../data/mock/mock_backend.dart';
import '../../data/models/booking.dart';
import '../state/session_controller.dart';

/// Demo panel, shown on the profile screen only in mock mode. Each button
/// triggers one of the situations the brief asks the app to handle.
class MockControlsCard extends StatelessWidget {
  const MockControlsCard({super.key, required this.backend});

  final MockBackend backend;

  void _toast(BuildContext context, String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _advanceStatus(BuildContext context) async {
    final email = context.read<SessionController>().user?.email;
    if (email == null) return;
    final open = backend
        .bookingsOf(email)
        .where((b) => !b.status.isTerminal)
        .toList();
    if (open.isEmpty) {
      _toast(context, 'No open bookings to update.');
      return;
    }
    final picked = await showModalBottomSheet<Booking>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Admin: move a booking forward')),
            for (final b in open)
              ListTile(
                title: Text(b.serviceName),
                subtitle: Text('${b.id} · ${b.status.label}'),
                onTap: () => Navigator.pop(context, b),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    final next = backend.advanceBookingStatus(picked.id);
    if (context.mounted && next != null) {
      _toast(context, '${picked.serviceName} → ${next.label} (sent live)');
    }
  }

  @override
  Widget build(BuildContext context) {
    final connectivity = context.watch<ConnectivityService>();
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ListTile(
            leading: Icon(Icons.science_outlined),
            title: Text('Mock controls'),
            subtitle: Text('Demo tools for the in-app mock backend'),
          ),
          SwitchListTile.adaptive(
            secondary: const Icon(Icons.wifi_off_rounded),
            title: const Text('Simulate offline'),
            value: connectivity.isSimulatingOffline,
            onChanged: connectivity.setSimulatedOffline,
          ),
          ListTile(
            leading: const Icon(Icons.swap_horiz_rounded),
            title: const Text('Admin: change a booking status'),
            subtitle: const Text('Pushed over the WebSocket'),
            onTap: () => _advanceStatus(context),
          ),
          ListTile(
            leading: const Icon(Icons.link_off_rounded),
            title: const Text('Drop the live connection'),
            subtitle: const Text('Watch it reconnect with backoff'),
            onTap: () {
              backend.dropSocketConnections();
              _toast(context, 'Socket dropped.');
            },
          ),
          ListTile(
            leading: const Icon(Icons.timer_off_outlined),
            title: const Text('Expire my session'),
            subtitle: const Text('Next request returns 401'),
            onTap: () {
              backend.expireAllTokens();
              _toast(context, 'Token expired. Pull to refresh any list.');
            },
          ),
          ListTile(
            leading: const Icon(Icons.dns_outlined),
            title: const Text('Fail the next request'),
            subtitle: const Text('Returns HTTP 500 once'),
            onTap: () {
              backend.forceNextError(500);
              _toast(context, 'The next request will fail with 500.');
            },
          ),
          ListTile(
            leading: const Icon(Icons.group_outlined),
            title: const Text('Lose the next booking race'),
            subtitle: const Text('Next booking returns 409 slot taken'),
            onTap: () {
              backend.loseNextBookingRace();
              _toast(context, 'Someone else will grab your next slot.');
            },
          ),
        ],
      ),
    );
  }
}
