/// Every route path in one place, so links and `context.go` calls cannot
/// drift from the router definition.
abstract final class Routes {
  static const splash = '/splash';
  static const login = '/login';
  static const register = '/register';

  static const services = '/services';
  static String serviceDetail(String id) => '/services/$id';
  static String bookService(String id) => '/services/$id/book';

  static const nearby = '/nearby';

  static const bookings = '/bookings';
  static String bookingDetail(String id) => '/bookings/$id';

  static const profile = '/profile';
}
