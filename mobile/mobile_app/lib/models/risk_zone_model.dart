import 'dart:math' as math;

class RiskZoneModel {
  final String id;
  final String name;
  final String riskType; // FLOOD, FIRE, LANDSLIDE, CYCLONE, EARTHQUAKE, INDUSTRIAL, MULTI_HAZARD
  final String severity; // LOW, MODERATE, HIGH, CRITICAL
  final double latitude;
  final double longitude;
  final double radiusKm;
  final String? geometryGeojson;
  final String? description;
  final bool active;
  final String source;
  final DateTime createdAt;

  RiskZoneModel({
    required this.id,
    required this.name,
    this.riskType = 'MULTI_HAZARD',
    this.severity = 'MODERATE',
    required this.latitude,
    required this.longitude,
    this.radiusKm = 2.5,
    this.geometryGeojson,
    this.description,
    this.active = true,
    this.source = 'GIS Risk Assessment',
    required this.createdAt,
  });

  bool get isCritical => severity == 'CRITICAL';
  bool get isHigh => severity == 'HIGH';

  /// Calculate distance in km from a given coordinate
  double distanceFrom(double targetLat, double targetLng) {
    const double p = 0.017453292519943295; // Math.PI / 180
    final double a = 0.5 -
        math.cos((targetLat - latitude) * p) / 2 +
        math.cos(latitude * p) *
            math.cos(targetLat * p) *
            (1 - math.cos((targetLng - longitude) * p)) /
            2;
    return 12742 * math.asin(math.sqrt(a)); // 2 * R * asin...
  }

  /// Check if a given coordinate falls inside this risk zone circle
  bool containsLocation(double targetLat, double targetLng) {
    return distanceFrom(targetLat, targetLng) <= radiusKm;
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'risk_type': riskType,
      'severity': severity,
      'latitude': latitude,
      'longitude': longitude,
      'radius_km': radiusKm,
      'geometry_geojson': geometryGeojson,
      'description': description,
      'active': active,
      'source': source,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory RiskZoneModel.fromMap(Map<String, dynamic> map, [String? docId]) {
    return RiskZoneModel(
      id: docId ?? map['id']?.toString() ?? '',
      name: map['name'] ?? 'Risk Zone',
      riskType: map['risk_type'] ?? map['riskType'] ?? 'MULTI_HAZARD',
      severity: map['severity'] ?? 'MODERATE',
      latitude: (map['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 0.0,
      radiusKm: (map['radius_km'] as num?)?.toDouble() ?? (map['radiusKm'] as num?)?.toDouble() ?? 2.5,
      geometryGeojson: map['geometry_geojson'] ?? map['geometryGeojson'],
      description: map['description'],
      active: map['active'] ?? true,
      source: map['source'] ?? 'GIS Risk Assessment',
      createdAt: map['created_at'] != null 
          ? DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
