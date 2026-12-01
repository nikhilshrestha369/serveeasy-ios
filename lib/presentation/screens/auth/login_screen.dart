import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/config/app_config.dart';
import '../../../core/errors/app_exception.dart';
import '../../../data/mock/mock_backend.dart';
import '../../router/routes.dart';
import '../../state/session_controller.dart';
import '../../theme/app_theme.dart';
import 'auth_form_layout.dart';
import 'validators.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _submitting = false;
  String? _formError;

  /// Field errors returned by the server (HTTP 400), shown under the fields.
  Map<String, String> _serverErrors = const {};

  @override
  void initState() {
    super.initState();
    final session = context.read<SessionController>();
    if (session.sessionExpired) {
      _formError = 'Your session has expired. Please sign in again.';
      session.clearExpiredFlag();
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _serverErrors = const {};
      _formError = null;
    });
    if (!_formKey.currentState!.validate()) return;

    setState(() => _submitting = true);
    try {
      // On success the router's redirect moves to the app.
      await context.read<SessionController>().login(
        email: _email.text,
        password: _password.text,
      );
    } on ValidationException catch (e) {
      setState(() => _serverErrors = e.fieldErrors);
      _formKey.currentState!.validate();
    } on AppException catch (e) {
      setState(() => _formError = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _fillDemoAccount() {
    _email.text = MockBackend.demoEmail;
    _password.text = MockBackend.demoPassword;
  }

  @override
  Widget build(BuildContext context) {
    final isMock = context.read<AppConfig>().isMock;
    return AuthFormLayout(
      title: 'Welcome back',
      subtitle: 'Sign in to book and track your services.',
      children: [
        if (_formError != null) ...[
          FormErrorBox(message: _formError!),
          Gaps.md,
        ],
        Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              children: [
                TextFormField(
                  key: const Key('login-email'),
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  autofillHints: const [AutofillHints.email],
                  validator: (v) =>
                      Validators.email(v) ?? _serverErrors['email'],
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    prefixIcon: Icon(Icons.mail_outline_rounded),
                  ),
                ),
                Gaps.md,
                PasswordField(
                  key: const Key('login-password'),
                  controller: _password,
                  validator: (v) =>
                      Validators.password(v) ?? _serverErrors['password'],
                  onSubmitted: (_) => _submit(),
                ),
              ],
            ),
          ),
        ),
        Gaps.lg,
        FilledButton(
          key: const Key('login-submit'),
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              : const Text('Sign in'),
        ),
        Gaps.sm,
        TextButton(
          onPressed: _submitting ? null : () => context.go(Routes.register),
          child: const Text('New here? Create an account'),
        ),
        if (isMock) ...[Gaps.md, _DemoAccountCard(onFill: _fillDemoAccount)],
      ],
    );
  }
}

class _DemoAccountCard extends StatelessWidget {
  const _DemoAccountCard({required this.onFill});

  final VoidCallback onFill;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const Icon(Icons.science_outlined),
      title: const Text('Mock backend'),
      subtitle: const Text(
        '${MockBackend.demoEmail}\n${MockBackend.demoPassword}',
      ),
      isThreeLine: true,
      trailing: TextButton(onPressed: onFill, child: const Text('Fill')),
    ),
  );
}
