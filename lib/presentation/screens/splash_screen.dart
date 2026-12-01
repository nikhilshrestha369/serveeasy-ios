import 'package:flutter/material.dart';

/// Shown while the stored session is checked. The router leaves this screen
/// as soon as `SessionController.status` is known.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Icon(
                Icons.home_repair_service_rounded,
                size: 72,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text('ServeEasy', style: theme.textTheme.headlineMedium),
            const SizedBox(height: 24),
            Semantics(
              label: 'Checking your session',
              child: const CircularProgressIndicator.adaptive(),
            ),
          ],
        ),
      ),
    );
  }
}
