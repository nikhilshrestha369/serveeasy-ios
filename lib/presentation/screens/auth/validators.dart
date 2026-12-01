/// Client-side form validation. Messages are short so they fit under a
/// field at large text sizes.
abstract final class Validators {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static const minPasswordLength = 8;

  static String? email(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Enter your email.';
    if (!_email.hasMatch(text)) return 'Enter a valid email address.';
    return null;
  }

  static String? password(String? value) {
    final text = value ?? '';
    if (text.isEmpty) return 'Enter your password.';
    if (text.length < minPasswordLength) {
      return 'Use at least $minPasswordLength characters.';
    }
    return null;
  }

  static String? name(String? value) =>
      (value?.trim() ?? '').isEmpty ? 'Enter your name.' : null;

  static String? confirmPassword(String? value, String password) =>
      value == password ? null : 'Passwords do not match.';
}
