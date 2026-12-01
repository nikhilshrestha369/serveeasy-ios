import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_theme.dart';

/// The signed-in frame: four tabs, each with its own navigation stack
/// (go_router's StatefulShellRoute keeps them alive when switching).
///
/// iPhone: bottom navigation bar. iPad / wide windows: navigation rail on
/// the left, which leaves room for the list-detail split.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _destinations = [
    (Icons.home_repair_service_outlined, Icons.home_repair_service, 'Services'),
    (Icons.map_outlined, Icons.map, 'Nearby'),
    (Icons.event_note_outlined, Icons.event_note, 'Bookings'),
    (Icons.person_outline, Icons.person, 'Profile'),
  ];

  void _select(int index) => navigationShell.goBranch(
    index,
    // Tapping the current tab again pops it back to its first screen.
    initialLocation: index == navigationShell.currentIndex,
  );

  @override
  Widget build(BuildContext context) {
    // Each tab draws its own app bar and offline banner.
    final body = navigationShell;

    if (Breakpoints.isExpanded(context)) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: _select,
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final (icon, selected, label) in _destinations)
                  NavigationRailDestination(
                    icon: Icon(icon),
                    selectedIcon: Icon(selected),
                    label: Text(label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }

    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: _select,
        destinations: [
          for (final (icon, selected, label) in _destinations)
            NavigationDestination(
              icon: Icon(icon),
              selectedIcon: Icon(selected),
              label: label,
            ),
        ],
      ),
    );
  }
}
