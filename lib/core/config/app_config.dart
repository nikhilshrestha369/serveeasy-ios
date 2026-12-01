/// Which backend the app talks to.
enum ApiMode { mock, real }

/// Build-time configuration, read from `--dart-define` values.
///
/// Example (real backend):
/// ```
/// flutter run --dart-define=API_MODE=real \
///   --dart-define=BASE_URL=https://api.example.com \
///   --dart-define=WS_URL=wss://api.example.com/ws/bookings
/// ```
/// With no defines the app runs against the in-app mock backend.
class AppConfig {
  const AppConfig({
    required this.apiMode,
    required this.baseUrl,
    required this.wsUrl,
  });

  factory AppConfig.fromEnvironment() {
    // String.fromEnvironment must be called with `const` so the value is
    // baked in at compile time.
    const mode = String.fromEnvironment('API_MODE', defaultValue: 'mock');
    const baseUrl = String.fromEnvironment(
      'BASE_URL',
      defaultValue: 'https://mock.serveeasy.local/api',
    );
    const wsUrl = String.fromEnvironment(
      'WS_URL',
      defaultValue: 'wss://mock.serveeasy.local/ws/bookings',
    );
    return const AppConfig(
      apiMode: mode == 'real' ? ApiMode.real : ApiMode.mock,
      baseUrl: baseUrl,
      wsUrl: wsUrl,
    );
  }

  final ApiMode apiMode;
  final String baseUrl;
  final String wsUrl;

  bool get isMock => apiMode == ApiMode.mock;
}
