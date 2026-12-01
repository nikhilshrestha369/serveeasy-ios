import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:serveeasy/core/config/app_config.dart';
import 'package:serveeasy/core/errors/app_exception.dart';
import 'package:serveeasy/presentation/screens/auth/login_screen.dart';
import 'package:serveeasy/presentation/state/session_controller.dart';

class _MockSession extends Mock implements SessionController {}

void main() {
  late _MockSession session;

  setUp(() {
    session = _MockSession();
    when(() => session.sessionExpired).thenReturn(false);
  });

  Future<void> pumpLogin(WidgetTester tester) => tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<AppConfig>.value(
          value: const AppConfig(
            apiMode: ApiMode.mock,
            baseUrl: 'https://mock',
            wsUrl: 'wss://mock',
          ),
        ),
        ChangeNotifierProvider<SessionController>.value(value: session),
      ],
      child: const MaterialApp(home: LoginScreen()),
    ),
  );

  Future<void> submit(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('login-submit')));
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pump();
  }

  testWidgets('empty form shows both required messages', (tester) async {
    await pumpLogin(tester);
    await submit(tester);

    expect(find.text('Enter your email.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);
    verifyNever(
      () => session.login(
        email: any(named: 'email'),
        password: any(named: 'password'),
      ),
    );
  });

  testWidgets('bad email and short password are rejected', (tester) async {
    await pumpLogin(tester);
    await tester.enterText(find.byKey(const Key('login-email')), 'demo@');
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('login-password')),
        matching: find.byType(TextField),
      ),
      'short',
    );
    await submit(tester);

    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
  });

  testWidgets('valid input calls login with the typed values', (tester) async {
    when(
      () => session.login(
        email: any(named: 'email'),
        password: any(named: 'password'),
      ),
    ).thenAnswer((_) async {});
    await pumpLogin(tester);

    await tester.enterText(
      find.byKey(const Key('login-email')),
      'demo@serveeasy.app',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('login-password')),
        matching: find.byType(TextField),
      ),
      'Password123',
    );
    await submit(tester);

    verify(
      () => session.login(email: 'demo@serveeasy.app', password: 'Password123'),
    ).called(1);
  });

  testWidgets('wrong credentials show the server message', (tester) async {
    when(
      () => session.login(
        email: any(named: 'email'),
        password: any(named: 'password'),
      ),
    ).thenThrow(const UnauthorizedException('Email or password is incorrect.'));
    await pumpLogin(tester);

    await tester.tap(find.text('Fill')); // demo account card (mock mode)
    await submit(tester);
    await tester.pump();

    expect(find.text('Email or password is incorrect.'), findsOneWidget);
  });
}
