import 'package:flutter_test/flutter_test.dart';
import 'package:serveeasy/core/logging/app_logger.dart';

void main() {
  test('redacts bearer tokens, JWTs and emails', () {
    const line =
        'GET /me Authorization: Bearer abc.def.ghi user=demo@serveeasy.app '
        'token=eyJhbGciOiJub25lIn0.eyJzdWIiOiJ1MSJ9.mock-signature';
    final out = AppLogger.redact(line);
    expect(out, isNot(contains('abc.def.ghi')));
    expect(out, isNot(contains('demo@serveeasy.app')));
    expect(out, isNot(contains('eyJzdWIiOiJ1MSJ9')));
    expect(out, contains('Bearer <redacted>'));
    expect(out, contains('<email>'));
  });

  test('leaves ordinary text alone', () {
    expect(
      AppLogger.redact('GET /services -> 200 (120ms)'),
      'GET /services -> 200 (120ms)',
    );
  });
}
