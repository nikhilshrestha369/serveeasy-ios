/// The business that performs a service, with its map location.
class ServiceProvider {
  const ServiceProvider({
    required this.id,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
  });

  factory ServiceProvider.fromJson(Map<String, dynamic> json) =>
      ServiceProvider(
        id: json['id'] as String,
        name: json['name'] as String,
        address: json['address'] as String,
        latitude: (json['lat'] as num).toDouble(),
        longitude: (json['lng'] as num).toDouble(),
      );

  final String id;
  final String name;
  final String address;
  final double latitude;
  final double longitude;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'address': address,
    'lat': latitude,
    'lng': longitude,
  };
}

/// Named `Service` in the API; `ServiceItem` here to avoid clashing with
/// framework names.
class ServiceItem {
  const ServiceItem({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.price,
    required this.durationMinutes,
    required this.isActive,
    required this.imageUrl,
    required this.rating,
    required this.provider,
    this.distanceKm,
  });

  factory ServiceItem.fromJson(Map<String, dynamic> json) => ServiceItem(
    id: json['id'] as String,
    name: json['name'] as String,
    description: json['description'] as String,
    category: json['category'] as String,
    price: (json['price'] as num).toDouble(),
    durationMinutes: (json['duration_minutes'] as num).toInt(),
    isActive: json['is_active'] as bool,
    imageUrl: json['image_url'] as String?,
    rating: (json['rating'] as num?)?.toDouble() ?? 0,
    provider: ServiceProvider.fromJson(
      json['provider'] as Map<String, dynamic>,
    ),
    distanceKm: (json['distance_km'] as num?)?.toDouble(),
  );

  final String id;
  final String name;
  final String description;
  final String category;

  /// Price in NPR.
  final double price;
  final int durationMinutes;

  /// Inactive services are shown as unavailable and cannot be booked.
  final bool isActive;
  final String? imageUrl;
  final double rating;
  final ServiceProvider provider;

  /// Only present when the list was requested with the user's location.
  final double? distanceKm;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'category': category,
    'price': price,
    'duration_minutes': durationMinutes,
    'is_active': isActive,
    'image_url': imageUrl,
    'rating': rating,
    'provider': provider.toJson(),
    if (distanceKm != null) 'distance_km': distanceKm,
  };
}

class TimeSlot {
  const TimeSlot({
    required this.start,
    required this.end,
    required this.isAvailable,
  });

  factory TimeSlot.fromJson(Map<String, dynamic> json) => TimeSlot(
    start: DateTime.parse(json['start'] as String),
    end: DateTime.parse(json['end'] as String),
    isAvailable: json['available'] as bool,
  );

  final DateTime start;
  final DateTime end;
  final bool isAvailable;
}
