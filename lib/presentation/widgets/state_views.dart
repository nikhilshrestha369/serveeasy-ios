import 'package:flutter/material.dart';

import '../../core/errors/app_exception.dart';
import '../theme/app_theme.dart';

/// Full-area loading indicator.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.label = 'Loading'});

  final String label;

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      label: label,
      child: const CircularProgressIndicator.adaptive(),
    ),
  );
}

/// Icon, title, message and an optional action, centred. Used by
/// [EmptyView] and [ErrorView].
class MessageView extends StatelessWidget {
  const MessageView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Scrollable so large Dynamic Type sizes never overflow.
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: Icon(icon, size: 56, color: theme.colorScheme.outline),
              ),
              Gaps.md,
              Text(
                title,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              if (message != null) ...[
                Gaps.sm,
                Text(
                  message!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              if (onAction != null) ...[
                Gaps.lg,
                OutlinedButton(
                  onPressed: onAction,
                  child: Text(actionLabel ?? 'Try again'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => MessageView(
    icon: icon,
    title: title,
    message: message,
    actionLabel: actionLabel,
    onAction: onAction,
  );
}

/// Shows an [AppException] with an icon that matches its kind and a retry
/// button.
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, required this.onRetry});

  final AppException error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final (icon, title) = switch (error) {
      OfflineException() ||
      NetworkException() => (Icons.wifi_off_rounded, 'You are offline'),
      ServerException() => (Icons.cloud_off_rounded, 'Server problem'),
      NotFoundException() => (Icons.search_off_rounded, 'Not found'),
      _ => (Icons.error_outline_rounded, 'Something went wrong'),
    };
    return MessageView(
      icon: icon,
      title: title,
      message: error.message,
      actionLabel: 'Try again',
      onAction: onRetry,
    );
  }
}

/// Shows an error as a snack bar. Used for actions (cancel, book) rather
/// than whole-screen loads.
void showErrorSnackBar(BuildContext context, AppException error) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(error.message)));
}
