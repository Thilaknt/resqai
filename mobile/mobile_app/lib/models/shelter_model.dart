import 'dart:math' as math;

class PrepositionedResourceModel {
  final String id;
  final String? shelterId;
  final String resourceName;
  final String resourceCategory; // DEWATERING_PUMP, SANDBAGS, RESCUE_BOAT, MEDICAL_KIT, GENERATOR, GENERAL
  final int quantity;
  final String unit;
  final String status; // PRE_POSITIONED, IN_TRANSIT, DEPLOYED, MAINTENANCE
  final double latitude;
  final double longitude;
  final String? notes;

  PrepositionedResourceModel({
    required this.id,
    this.shelterId,
    required this.resourceName,
    this.resourceCategory = 'GENERAL',
    this.quantity = 1,
    this.unit = 'units',
    this.status = 'PRE_POSITIONED',
    required this.latitude,
    required this.longitude,
    this.notes,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'shelter_id': shelterId,
      'resource_name': resourceName,
      'resource_category': resourceCategory,
      'quantity': quantity,
      'unit': unit,
      'status': status,
      'latitude': latitude,
      'longitude': longitude,
      'notes': notes,
    };
  }

  factory PrepositionedResourceModel.fromMap(Map<String, dynamic> map, [String? id]) {
    return PrepositionedResourceModel(
      id: id ?? map['id']?.toString() ?? '',
      shelterId: map['shelter_id']?.toString() ?? map['shelterId']?.toString(),
      resourceName: map['resource_name'] ?? map['resourceName'] ?? '',
      resourceCategory: map['resource_category'] ?? map['resourceCategory'] ?? 'GENERAL',
      quantity: (map['quantity'] as num?)?.toInt() ?? 1,
      unit: map['unit'] ?? 'units',
      status: map['status'] ?? 'PRE_POSITIONED',
      latitude: (map['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 0.0,
      notes: map['notes'],
    );
  }
}

class ShelterModel {
  final String id;
  final String name;
  final String shelterType; // HIGH_SCHOOL, STADIUM, COMMUNITY_HALL, RELIEF_CAMP
  final int capacity;
  final int currentOccupancy;
  final double latitude;
  final double longitude;
  final String? address;
  final String status; // OPERATIONAL, STANDBY, FULL, CLOSED
  final String? contactPhone;
  final List<String> facilities;
  final List<PrepositionedResourceModel> resources;
  final DateTime createdAt;
  final DateTime? updatedAt;

  ShelterModel({
    required this.id,
    required this.name,
    this.shelterType = 'COMMUNITY_HALL',
    required this.capacity,
    this.currentOccupancy = 0,
    required this.latitude,
    required this.longitude,
    this.address,
    this.status = 'OPERATIONAL',
    this.contactPhone,
    this.facilities = const [],
    this.resources = const [],
    required this.createdAt,
    this.updatedAt,
  });

  double get occupancyRate => capacity > 0 ? (currentOccupancy / capacity).clamp(0.0, 1.0) : 0.0;
  bool get isFull => currentOccupancy >= capacity || status == 'FULL';
  int get availableSpots => (capacity - currentOccupancy).clamp(0, capacity);

  /// Calculate distance in km from a given coordinate using haversine formula
  double distanceFrom(double targetLat, double targetLng) {
    if (latitude == 0.0 && longitude == 0.0) return 9999.0;
    const double p = 0.017453292519943295; // Math.PI / 180
    final double a = 0.5 -
        math.cos((targetLat - latitude) * p) / 2 +
        math.cos(latitude * p) *
            math.cos(targetLat * p) *
            (1 - math.cos((targetLng - longitude) * p)) /
            2;
    return 12742 * math.asin(math.sqrt(a));
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'shelter_type': shelterType,
      'capacity': capacity,
      'current_occupancy': currentOccupancy,
      'latitude': latitude,
      'longitude': longitude,
      'address': address,
      'status': status,
      'contact_phone': contactPhone,
      'facilities': facilities,
      'resources': resources.map((r) => r.toMap()).toList(),
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
    };
  }

  factory ShelterModel.fromMap(Map<String, dynamic> map, [String? docId]) {
    List<String> parsedFacilities = [];
    if (map['facilities'] is List) {
      parsedFacilities = List<String>.from(map['facilities']);
    } else if (map['facilities'] is String && map['facilities'].toString().isNotEmpty) {
      try {
        parsedFacilities = map['facilities'].toString().replaceAll('[', '').replaceAll(']', '').replaceAll('"', '').split(',').map((e) => e.trim()).toList();
      } catch (_) {}
    }

    List<PrepositionedResourceModel> parsedResources = [];
    if (map['resources'] is List) {
      parsedResources = (map['resources'] as List)
          .map((r) => PrepositionedResourceModel.fromMap(r as Map<String, dynamic>))
          .toList();
    }

    return ShelterModel(
      id: docId ?? map['id']?.toString() ?? '',
      name: map['name'] ?? '',
      shelterType: map['shelter_type'] ?? map['shelterType'] ?? 'COMMUNITY_HALL',
      capacity: (map['capacity'] as num?)?.toInt() ?? 100,
      currentOccupancy: (map['current_occupancy'] as num?)?.toInt() ?? (map['currentOccupancy'] as num?)?.toInt() ?? 0,
      latitude: (map['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 0.0,
      address: map['address'],
      status: map['status'] ?? 'OPERATIONAL',
      contactPhone: map['contact_phone'] ?? map['contactPhone'],
      facilities: parsedFacilities,
      resources: parsedResources,
      createdAt: map['created_at'] != null 
          ? DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: map['updated_at'] != null 
          ? DateTime.tryParse(map['updated_at'].toString())
          : null,
    );
  }

  ShelterModel copyWith({
    String? id,
    String? name,
    String? shelterType,
    int? capacity,
    int? currentOccupancy,
    double? latitude,
    double? longitude,
    String? address,
    String? status,
    String? contactPhone,
    List<String>? facilities,
    List<PrepositionedResourceModel>? resources,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ShelterModel(
      id: id ?? this.id,
      name: name ?? this.name,
      shelterType: shelterType ?? this.shelterType,
      capacity: capacity ?? this.capacity,
      currentOccupancy: currentOccupancy ?? this.currentOccupancy,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      address: address ?? this.address,
      status: status ?? this.status,
      contactPhone: contactPhone ?? this.contactPhone,
      facilities: facilities ?? this.facilities,
      resources: resources ?? this.resources,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
