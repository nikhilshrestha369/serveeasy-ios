import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';

import '../../app/deep_links.dart';
import '../../data/models/service.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/register_screen.dart';
import '../screens/bookings/booking_detail_screen.dart';
import '../screens/bookings/bookings_screen.dart';
import '../screens/home_shell.dart';
import '../screens/nearby/nearby_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/services/book_service_screen.dart';
import '../screens/services/service_detail_screen.dart';
import '../screens/services/services_screen.dart';
import '../screens/splash_screen.dart';
import '../state/session_controller.dart';
import '../theme/app_theme.dart';
import 'routes.dart';

/// Builds the app router.
///
/// [SessionController] is the `refreshListenable`, so every login, logout or
/// 401 re-runs the redirect and the user lands on the right screen without
/// any screen calling `context.go` itself.
GoRouter createRouter({
  required SessionController session,
  required DeepLinkController deepLinks,
  void Function(BuildContext context)? onBookingCreated,
}) {
  String? redirect(BuildContext context, GoRouterState state) {
    // A link opened from Safari or `xcrun simctl openurl` arrives here as
    // the full URL (serveeasy://bookings/<id>).
    final linkRoute = state.uri.hasScheme ? routeForLink(state.uri) : null;
    final status = session.status;
    if (linkRoute != null) {
      if (status == SessionStatus.authenticated) return linkRoute;
      deepLinks.keepPending(linkRoute);
      return status == SessionStatus.unknown ? Routes.splash : Routes.login;
    }

    final location = state.matchedLocation;
    final onAuthScreen =
        location == Routes.login || location == Routes.register;
    switch (status) {
      case SessionStatus.unknown:
        return location == Routes.splash ? null : Routes.splash;
      case SessionStatus.unauthenticated:
        return onAuthScreen ? null : Routes.login;
      case SessionStatus.authenticated:
        if (onAuthScreen || location == Routes.splash) {
          // Open a link that arrived while signed out, else the home tab.
          return deepLinks.takePending() ?? Routes.services;
        }
        return null;
    }
  }

  return GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: session,
    redirect: redirect,
    // Unknown paths (for example a mistyped link) go home instead of an
    // error page.
    onException: (context, state, router) => router.go(Routes.services),
    routes: [
      GoRoute(
        path: Routes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: Routes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: Routes.register,
        builder: (context, state) => const RegisterScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => HomeShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.services,
                builder: (context, state) => const ServicesScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    pageBuilder: (context, state) {
                      final id = state.pathParameters['id']!;
                      return _adaptivePage(
                        state,
                        compact: ServiceDetailScreen(serviceId: id),
                        expanded: ServicesScreen(selectedId: id),
                      );
                    },
                    routes: [
                      GoRoute(
                        path: 'book',
                        builder: (context, state) => BookServiceScreen(
                          serviceId: state.pathParameters['id']!,
                          service: state.extra is ServiceItem
                              ? state.extra! as ServiceItem
                              : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.nearby,
                builder: (context, state) => NearbyScreen(
                  selectedProviderId: state.uri.queryParameters['provider'],
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.bookings,
                builder: (context, state) => const BookingsScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    pageBuilder: (context, state) {
                      final id = state.pathParameters['id']!;
                      // `extra: true` means "just booked": ask for
                      // notification permission once the screen is shown.
                      final onShown = state.extra == true
                          ? onBookingCreated
                          : null;
                      return _adaptivePage(
                        state,
                        compact: BookingDetailScreen(
                          bookingId: id,
                          onShown: onShown,
                        ),
                        expanded: BookingsScreen(selectedId: id),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.profile,
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

/// Detail routes: on iPhone a pushed page with the iOS slide transition; on
/// iPad the same route shows the list-detail split with no transition, so
/// selecting an item just updates the right pane.
Page<void> _adaptivePage(
  GoRouterState state, {
  required Widget compact,
  required Widget expanded,
}) => CustomTransitionPage<void>(
  key: state.pageKey,
  child: Builder(
    builder: (context) => Breakpoints.isExpanded(context) ? expanded : compact,
  ),
  transitionDuration: const Duration(milliseconds: 350),
  transitionsBuilder: (context, animation, secondaryAnimation, child) =>
      Breakpoints.isExpanded(context)
      ? child
      : CupertinoPageTransition(
          primaryRouteAnimation: animation,
          secondaryRouteAnimation: secondaryAnimation,
          linearTransition: false,
          child: child,
        ),
);
