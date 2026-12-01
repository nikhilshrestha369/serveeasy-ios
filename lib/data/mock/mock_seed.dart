/// Seed data for the in-app mock backend: providers around the Kathmandu
/// valley and the services they offer. All names are fictional.
library;

class SeedProvider {
  const SeedProvider(this.id, this.name, this.address, this.lat, this.lng);

  final String id;
  final String name;
  final String address;
  final double lat;
  final double lng;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'address': address,
    'lat': lat,
    'lng': lng,
  };
}

class SeedService {
  const SeedService(
    this.name,
    this.category,
    this.description,
    this.price,
    this.durationMinutes, {
    this.isActive = true,
  });

  final String name;
  final String category;
  final String description;
  final double price;
  final int durationMinutes;
  final bool isActive;
}

const seedProviders = <SeedProvider>[
  SeedProvider(
    'p1',
    'Sparkle Home Care',
    'Thamel, Kathmandu',
    27.7154,
    85.3123,
  ),
  SeedProvider('p2', 'FixIt Plumbing Co.', 'Patan, Lalitpur', 27.6727, 85.3253),
  SeedProvider(
    'p3',
    'Bright Volt Electricals',
    'New Baneshwor, Kathmandu',
    27.6915,
    85.3420,
  ),
  SeedProvider('p4', 'Lotus Beauty Studio', 'Bhaktapur', 27.6710, 85.4298),
  SeedProvider(
    'p5',
    'CoolTech Appliance Care',
    'Boudha, Kathmandu',
    27.7215,
    85.3620,
  ),
  SeedProvider('p6', 'Fresh Coat Painters', 'Kirtipur', 27.6787, 85.2775),
  SeedProvider(
    'p7',
    'GreenShield Pest Control',
    'Maharajgunj, Kathmandu',
    27.7369,
    85.3300,
  ),
  SeedProvider('p8', 'Swift Movers', 'Koteshwor, Kathmandu', 27.6789, 85.3490),
  SeedProvider(
    'p9',
    'Jawalakhel Handyman Hub',
    'Jawalakhel, Lalitpur',
    27.6733,
    85.3138,
  ),
  SeedProvider(
    'p10',
    'Hilltop Home Services',
    'Budhanilkantha',
    27.7650,
    85.3650,
  ),
];

const seedCategories = <String>[
  'Cleaning',
  'Plumbing',
  'Electrical',
  'Beauty',
  'Appliance Repair',
  'Painting',
  'Pest Control',
  'Moving',
];

const seedServices = <SeedService>[
  SeedService(
    'Deep Home Cleaning',
    'Cleaning',
    'Full-house deep clean including kitchen degreasing, bathroom descaling and floor scrubbing.',
    4500,
    240,
  ),
  SeedService(
    'Sofa & Carpet Shampoo',
    'Cleaning',
    'Shampoo and vacuum extraction for sofas and carpets. Dries in 4-6 hours.',
    2500,
    120,
  ),
  SeedService(
    'Kitchen Cleaning',
    'Cleaning',
    'Cabinets, chimney, stove and tiles cleaned and sanitised.',
    2000,
    120,
  ),
  SeedService(
    'Bathroom Cleaning',
    'Cleaning',
    'Descaling of tiles and fittings, drain cleaning and disinfection.',
    1200,
    60,
  ),
  SeedService(
    'Tap & Leak Repair',
    'Plumbing',
    'Fix dripping taps, leaking joints and replace washers.',
    800,
    60,
  ),
  SeedService(
    'Blocked Drain Clearing',
    'Plumbing',
    'Clear blocked sinks, basins and floor drains with professional tools.',
    1500,
    60,
  ),
  SeedService(
    'Water Tank Cleaning',
    'Plumbing',
    'Drain, scrub and disinfect overhead or underground water tanks.',
    3000,
    180,
  ),
  SeedService(
    'Geyser Installation',
    'Plumbing',
    'Install a new electric geyser with fittings and safety valve.',
    2200,
    120,
    isActive: false,
  ),
  SeedService(
    'Wiring Inspection',
    'Electrical',
    'Safety check of household wiring, earthing and the distribution board.',
    1000,
    60,
  ),
  SeedService(
    'Fan & Light Installation',
    'Electrical',
    'Install ceiling fans, lights or switches. Price per visit.',
    700,
    60,
  ),
  SeedService(
    'Inverter Setup',
    'Electrical',
    'Install and configure a home inverter with battery.',
    2500,
    120,
  ),
  SeedService(
    'Haircut at Home',
    'Beauty',
    'Professional haircut and styling at your home.',
    900,
    60,
  ),
  SeedService(
    'Bridal Makeup',
    'Beauty',
    'Complete bridal makeup with a trial session.',
    15000,
    180,
  ),
  SeedService(
    'Manicure & Pedicure',
    'Beauty',
    'Classic manicure and pedicure with nail polish.',
    1800,
    90,
  ),
  SeedService(
    'AC Servicing',
    'Appliance Repair',
    'Filter cleaning, gas pressure check and cooling test for split ACs.',
    1800,
    90,
  ),
  SeedService(
    'Washing Machine Repair',
    'Appliance Repair',
    'Diagnosis and repair of front and top-load washing machines.',
    1200,
    60,
  ),
  SeedService(
    'Refrigerator Repair',
    'Appliance Repair',
    'Cooling issues, gas refill and thermostat replacement.',
    1500,
    90,
  ),
  SeedService(
    'Room Painting',
    'Painting',
    'Interior painting of one room with two coats of emulsion.',
    8000,
    480,
  ),
  SeedService(
    'Wall Texture Design',
    'Painting',
    'Decorative texture painting for a feature wall.',
    6000,
    300,
    isActive: false,
  ),
  SeedService(
    'Cockroach Control',
    'Pest Control',
    'Gel treatment for kitchens and bathrooms. Odourless and safe.',
    1600,
    60,
  ),
  SeedService(
    'Termite Treatment',
    'Pest Control',
    'Drill-fill-seal anti-termite treatment for walls and wood.',
    5500,
    240,
  ),
  SeedService(
    'Local House Shifting',
    'Moving',
    'Packing, loading, transport and unloading within the valley.',
    12000,
    480,
  ),
  SeedService(
    'Single Item Moving',
    'Moving',
    'Move one large item such as a sofa, bed or fridge.',
    2000,
    60,
  ),
  SeedService(
    'Furniture Assembly',
    'Moving',
    'Assemble beds, wardrobes, desks and shelves.',
    1000,
    90,
  ),
];
