import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../router/routes.dart';
import '../../state/session_controller.dart';
import '../../theme/app_theme.dart';
import 'auth_form_layout.dart';
import 'validators.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool _submitting = false;
  String? _formError;
  Map<String, String> _serverErrors = const {};

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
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
      await context.read<SessionController>().register(
        name: _name.text,
        email: _email.text,
        password: _password.text,
      );
    } on ValidationException catch (e) {
      setState(() => _serverErrors = e.fieldErrors);
      _formKey.currentState!.validate();
    } on ConflictException catch (e) {
      // EMAIL_TAKEN belongs under the email field.
      setState(() => _serverErrors = {'email': e.message});
      _formKey.currentState!.validate();
    } on AppException catch (e) {
      setState(() => _formError = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthFormLayout(
    title: 'Create account',
    subtitle: 'Book trusted home services in a few taps.',
    children: [
      if (_formError != null) ...[FormErrorBox(message: _formError!), Gaps.md],
      Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            children: [
              TextFormField(
                controller: _name,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                validator: (v) => Validators.name(v) ?? _serverErrors['name'],
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
              ),
              Gaps.md,
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                autofillHints: const [AutofillHints.email],
                validator: (v) => Validators.email(v) ?? _serverErrors['email'],
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.mail_outline_rounded),
                ),
              ),
              Gaps.md,
              PasswordField(
                controller: _password,
                isNewPassword: true,
                textInputAction: TextInputAction.next,
                validator: (v) =>
                    Validators.password(v) ?? _serverErrors['password'],
              ),
              Gaps.md,
              PasswordField(
                controller: _confirm,
                label: 'Confirm password',
                isNewPassword: true,
                validator: (v) => Validators.confirmPassword(v, _password.text),
                onSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
      ),
      Gaps.lg,
      FilledButton(
        onPressed: _submitting ? null : _submit,
        child: _submitting
            ? const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            : const Text('Create account'),
      ),
      Gaps.sm,
      TextButton(
        onPressed: _submitting ? null : () => context.go(Routes.login),
        child: const Text('Already have an account? Sign in'),
      ),
    ],
  );
}
