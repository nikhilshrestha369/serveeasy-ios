import Flutter
import UIKit

/// Entry point: Flutter's generated plugin registrant calls `register(with:)`
/// once, when the engine starts. It wires every channel to its module.
public final class ServeEasyNativePlugin: NSObject, FlutterPlugin {
  private let keychain = KeychainModule()
  private let location = LocationModule()
  private let connectivity = ConnectivityModule()

  public static func register(with registrar: FlutterPluginRegistrar) {
    let messenger = registrar.messenger()
    let instance = ServeEasyNativePlugin()

    FlutterMethodChannel(name: KeychainModule.channelName, binaryMessenger: messenger)
      .setMethodCallHandler(instance.keychain.handle)

    FlutterMethodChannel(name: LocationModule.methodChannelName, binaryMessenger: messenger)
      .setMethodCallHandler(instance.location.handle)
    FlutterEventChannel(name: LocationModule.eventChannelName, binaryMessenger: messenger)
      .setStreamHandler(instance.location)

    FlutterEventChannel(name: ConnectivityModule.eventChannelName, binaryMessenger: messenger)
      .setStreamHandler(instance.connectivity)

    FlutterMethodChannel(name: AppEvents.methodChannelName, binaryMessenger: messenger)
      .setMethodCallHandler(AppEvents.shared.handle)
    FlutterEventChannel(name: AppEvents.eventChannelName, binaryMessenger: messenger)
      .setStreamHandler(AppEvents.shared)
    AppEvents.shared.install()

    registrar.register(
      ProviderMapFactory(messenger: messenger), withId: ProviderMapFactory.viewType)

    // Receive application callbacks such as the APNs device token.
    registrar.addApplicationDelegate(instance)
  }

  // MARK: FlutterApplicationLifeCycleDelegate

  public func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    AppEvents.shared.didRegister(deviceToken: deviceToken)
  }

  public func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    AppEvents.shared.didFailToRegister(error)
  }
}
