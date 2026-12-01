import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

enum LogLevel { debug, info, warning, error }

/// Small wrapper around `dart:developer` logging.
///
/// Every message goes through [redact] first, so a token or an email address
/// that slips into a log line by accident is masked before it is written.
/// Logging is off in release builds.
class AppLogger {
  const AppLogger(this.tag);

  final String tag;

  static bool enabled = !kReleaseMode;

  void debug(String message) => _log(LogLevel.debug, message);
  void info(String message) => _log(LogLevel.info, message);
  void warning(String message, [Object? error]) =>
      _log(LogLevel.warning, message, error);
  void error(String message, [Object? error, StackTrace? stackTrace]) =>
      _log(LogLevel.error, message, error, stackTrace);

  void _log(
    LogLevel level,
    String message, [
    Object? error,
    StackTrace? stackTrace,
  ]) {
    if (!enabled) return;
    developer.log(
      redact(message),
      name: 'ServeEasy.$tag',
      level: _levelValue(level),
      error: error == null ? null : redact(error.toString()),
      stackTrace: stackTrace,
    );
  }

  static int _levelValue(LogLevel level) => switch (level) {
    LogLevel.debug => 500,
    LogLevel.info => 800,
    LogLevel.warning => 900,
    LogLevel.error => 1000,
  };

  static final _bearer = RegExp(r'Bearer\s+[A-Za-z0-9\-_.=]+');
  static final _jwt = RegExp(
    r'[A-Za-z0-9\-_=]{8,}\.[A-Za-z0-9\-_=]{8,}\.[A-Za-z0-9\-_.=]*',
  );
  static final _email = RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+');

  /// Masks bearer tokens, JWT-shaped strings and email addresses.
  @visibleForTesting
  static String redact(String input) => input
      .replaceAll(_bearer, 'Bearer <redacted>')
      .replaceAll(_jwt, '<token>')
      .replaceAll(_email, '<email>');
}
