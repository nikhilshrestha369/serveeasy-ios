import 'package:flutter/material.dart';

/// iPad layout: list on the left, detail on the right, in both orientations.
/// On iPhone-width screens the caller shows only one of them.
class ListDetailLayout extends StatelessWidget {
  const ListDetailLayout({
    super.key,
    required this.list,
    required this.detail,
    this.listWidth = 380,
  });

  final Widget list;
  final Widget detail;
  final double listWidth;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(width: listWidth, child: list),
      const VerticalDivider(width: 1),
      Expanded(child: detail),
    ],
  );
}

/// Right-hand pane before anything is selected.
class DetailPlaceholder extends StatelessWidget {
  const DetailPlaceholder({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Icon(icon, size: 64, color: scheme.outline),
            ),
            const SizedBox(height: 12),
            Text(text, style: TextStyle(color: scheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
