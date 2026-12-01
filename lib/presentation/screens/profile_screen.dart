import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/mock/mock_backend.dart';
import '../state/session_controller.dart';
import '../theme/app_theme.dart';
import 'mock_controls_card.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showAdaptiveDialog<bool>(
      context: context,
      builder: (context) => AlertDialog.adaptive(
        title: const Text('Sign out?'),
        content: const Text(
          'Saved bookings and services on this device will be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await context.read<SessionController>().logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.select<SessionController, String?>(
      (s) => s.user?.name,
    );
    final email = context.select<SessionController, String?>(
      (s) => s.user?.email,
    );
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: CircleAvatar(
              radius: 40,
              child: Text(
                (user ?? '?').characters.first.toUpperCase(),
                style: theme.textTheme.headlineMedium,
              ),
            ),
          ),
          Gaps.md,
          Text(
            user ?? '',
            style: theme.textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          Text(
            email ?? '',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          Gaps.lg,
          if (context.read<MockBackend?>() case final backend?) ...[
            MockControlsCard(backend: backend),
            Gaps.md,
          ],
          Card(
            child: ListTile(
              leading: Icon(
                Icons.logout_rounded,
                color: theme.colorScheme.error,
              ),
              title: Text(
                'Sign out',
                style: TextStyle(color: theme.colorScheme.error),
              ),
              onTap: () => _confirmLogout(context),
            ),
          ),
        ],
      ),
    );
  }
}
