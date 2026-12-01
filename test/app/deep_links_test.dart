import 'package:flutter_test/flutter_test.dart';
import 'package:serveeasy/app/deep_links.dart';

void main() {
  test('custom scheme booking link', () {
    expect(
      routeForLink(Uri.parse('serveeasy://bookings/b1001')),
      '/bookings/b1001',
    );
  });

  test('universal link', () {
    expect(
      routeForLink(Uri.parse('https://serveeasy.app/bookings/b7')),
      '/bookings/b7',
    );
  });

  test('links we do not handle return null', () {
    expect(routeForLink(Uri.parse('serveeasy://bookings')), isNull);
    expect(routeForLink(Uri.parse('serveeasy://services/s1')), isNull);
    expect(routeForLink(Uri.parse('https://evil.example/bookings/b1')), isNull);
    expect(routeForLink(Uri.parse('serveeasy://bookings/b1/extra')), isNull);
  });

  test('a link opened while signed out is kept until login', () {
    final controller = DeepLinkController();
    expect(controller.open(Uri.parse('serveeasy://bookings/b9')), isTrue);
    expect(controller.takePending(), '/bookings/b9');
    expect(controller.takePending(), isNull, reason: 'consumed once');
  });
}
