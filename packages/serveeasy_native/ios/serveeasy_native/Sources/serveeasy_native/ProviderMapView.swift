import Flutter
import MapKit
import UIKit

/// Creates one `ProviderMapView` per `UiKitView` on the Dart side.
final class ProviderMapFactory: NSObject, FlutterPlatformViewFactory {
  static let viewType = "com.serveeasy/provider-map"

  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?)
    -> FlutterPlatformView
  {
    ProviderMapView(frame: frame, viewId: viewId, arguments: args, messenger: messenger)
  }

  /// Lets Dart pass `creationParams` as a map.
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }
}

/// A provider pin.
final class ProviderAnnotation: NSObject, MKAnnotation {
  let id: String
  let coordinate: CLLocationCoordinate2D
  let title: String?
  let subtitle: String?

  init?(_ dictionary: [String: Any]) {
    guard let id = dictionary["id"] as? String,
      let lat = dictionary["lat"] as? Double,
      let lng = dictionary["lng"] as? Double
    else { return nil }
    self.id = id
    self.coordinate = CLLocationCoordinate2D(latitude: lat, longitude: lng)
    self.title = dictionary["title"] as? String
    self.subtitle = dictionary["subtitle"] as? String
  }
}

/// MKMapView shown inside Flutter.
///
/// Dart -> Swift on `com.serveeasy/provider-map/<id>`:
///   `update {pins: [{id, title, subtitle, lat, lng}], selectedId?}`
/// Swift -> Dart: `pinTapped {id}` when the user selects a pin.
///
/// Each view has its own channel (suffix = view id), so two maps never mix
/// up their messages. The handler is removed in `deinit` so a closed map
/// does not keep receiving calls.
final class ProviderMapView: NSObject, FlutterPlatformView, MKMapViewDelegate {
  private static let reuseId = "provider"

  private let mapView: MKMapView
  private let channel: FlutterMethodChannel

  init(frame: CGRect, viewId: Int64, arguments: Any?, messenger: FlutterBinaryMessenger) {
    mapView = MKMapView(frame: frame)
    channel = FlutterMethodChannel(
      name: "com.serveeasy/provider-map/\(viewId)", binaryMessenger: messenger)
    super.init()

    mapView.delegate = self
    mapView.showsUserLocation = true
    mapView.pointOfInterestFilter = .excludingAll
    mapView.register(
      MKMarkerAnnotationView.self,
      forAnnotationViewWithReuseIdentifier: Self.reuseId)

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      switch call.method {
      case "update":
        self.apply(call.arguments as? [String: Any] ?? [:])
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    if let args = arguments as? [String: Any] { apply(args) }
  }

  deinit {
    channel.setMethodCallHandler(nil)
  }

  func view() -> UIView { mapView }

  private func apply(_ args: [String: Any]) {
    let pins = (args["pins"] as? [[String: Any]] ?? []).compactMap(ProviderAnnotation.init)
    mapView.removeAnnotations(mapView.annotations.filter { $0 is ProviderAnnotation })
    mapView.addAnnotations(pins)

    if let selectedId = args["selectedId"] as? String,
      let pin = pins.first(where: { $0.id == selectedId })
    {
      mapView.setRegion(
        MKCoordinateRegion(
          center: pin.coordinate, latitudinalMeters: 2500, longitudinalMeters: 2500),
        animated: false)
      mapView.selectAnnotation(pin, animated: true)
    } else if !pins.isEmpty {
      mapView.showAnnotations(pins, animated: false)
    }
  }

  // MARK: MKMapViewDelegate

  func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
    guard let provider = annotation as? ProviderAnnotation else {
      return nil  // default blue dot for the user's location
    }
    let view =
      mapView.dequeueReusableAnnotationView(withIdentifier: Self.reuseId, for: provider)
      as? MKMarkerAnnotationView
    view?.glyphImage = UIImage(systemName: "wrench.fill")
    view?.markerTintColor = UIColor(red: 0.05, green: 0.49, blue: 0.53, alpha: 1)
    view?.canShowCallout = true
    view?.accessibilityLabel = provider.title
    return view
  }

  func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
    guard let provider = view.annotation as? ProviderAnnotation else { return }
    channel.invokeMethod("pinTapped", arguments: ["id": provider.id])
  }
}
