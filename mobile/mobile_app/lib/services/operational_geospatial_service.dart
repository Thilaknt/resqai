import 'dart:math' as math;

/// Operational Station Definition
class EmergencyStationCoords {
  final String stationId;
  final String stationName;
  final String serviceCategory; // FIRE_RESCUE, MEDICAL, POLICE, DISASTER_MGMT
  final double latitude;
  final double longitude;

  const EmergencyStationCoords({
    required this.stationId,
    required this.stationName,
    required this.serviceCategory,
    required this.latitude,
    required this.longitude,
  });
}

/// Operational Proximity Result — Phase 6.0
class ProximityDistanceResult {
  final double? distanceKm; // Straight-line Haversine distance
  final String formattedDistance; // e.g. "4.12 km (Straight-line)"
  final String stationName;
  final String stationCoords;
  final bool isLocationAvailable;
  final String? roadEta; // e.g. "6 mins (Road: 4.8 km)" or "ROUTING_UNAVAILABLE"
  final double? roadDistanceKm; // Verified road distance in km
  final String? routingProvider; // e.g. "OSRM_DRIVING"
  final String? routingStatus; // 'OK', 'ROUTING_UNAVAILABLE', 'ROUTING_NOT_CONFIGURED', 'LOCATION_UNAVAILABLE'

  const ProximityDistanceResult({
    this.distanceKm,
    required this.formattedDistance,
    required this.stationName,
    required this.stationCoords,
    required this.isLocationAvailable,
    this.roadEta,
    this.roadDistanceKm,
    this.routingProvider,
    this.routingStatus,
  });

  ProximityDistanceResult copyWithRoadRoute({
    double? roadDistanceKm,
    String? roadEta,
    String? routingProvider,
    String? routingStatus,
  }) {
    return ProximityDistanceResult(
      distanceKm: distanceKm,
      formattedDistance: formattedDistance,
      stationName: stationName,
      stationCoords: stationCoords,
      isLocationAvailable: isLocationAvailable,
      roadEta: roadEta ?? this.roadEta,
      roadDistanceKm: roadDistanceKm ?? this.roadDistanceKm,
      routingProvider: routingProvider ?? this.routingProvider,
      routingStatus: routingStatus ?? this.routingStatus,
    );
  }
}

/// Authoritative Geospatial distance calculator for Emergency Dashboards
class OperationalGeospatialService {
  /// Base station coordinates for Tiptur operational sector (Exactly TWO official services)
  static const Map<String, EmergencyStationCoords> stations = {
    'FIRE_RESCUE': EmergencyStationCoords(
      stationId: 'AGY-FIRE-TIPTUR',
      stationName: 'Tiptur Fire & Rescue Command',
      serviceCategory: 'FIRE_RESCUE',
      latitude: 13.3210,
      longitude: 76.5350,
    ),
    'MEDICAL': EmergencyStationCoords(
      stationId: 'AGY-EMS-TIPTUR',
      stationName: 'Tiptur General Hospital Trauma & EMS',
      serviceCategory: 'MEDICAL',
      latitude: 13.1820,
      longitude: 76.4150,
    ),
  };

  /// Haversine straight-line distance in kilometers
  static double calculateHaversineKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double earthRadiusKm = 6371.0;
    final dLat = _deg2rad(lat2 - lat1);
    final dLon = _deg2rad(lon2 - lon1);

    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_deg2rad(lat1)) *
            math.cos(_deg2rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);

    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  static double _deg2rad(double deg) => deg * (math.pi / 180.0);

  /// Calculate distance from a designated service station to an incident
  static ProximityDistanceResult calculateStationProximity({
    required String serviceCategory,
    required double? incidentLat,
    required double? incidentLon,
  }) {
    final catKey = serviceCategory.toUpperCase();
    final station = stations[catKey] ?? stations['FIRE_RESCUE']!;

    if (incidentLat == null ||
        incidentLon == null ||
        (incidentLat == 0.0 && incidentLon == 0.0)) {
      return ProximityDistanceResult(
        distanceKm: null,
        formattedDistance: 'LOCATION_UNAVAILABLE',
        stationName: station.stationName,
        stationCoords: '${station.latitude.toStringAsFixed(4)}, ${station.longitude.toStringAsFixed(4)}',
        isLocationAvailable: false,
      );
    }

    final dist = calculateHaversineKm(
      station.latitude,
      station.longitude,
      incidentLat,
      incidentLon,
    );

    return ProximityDistanceResult(
      distanceKm: dist,
      formattedDistance: '${dist.toStringAsFixed(2)} km (Straight-line)',
      stationName: station.stationName,
      stationCoords: '${station.latitude.toStringAsFixed(4)}, ${station.longitude.toStringAsFixed(4)}',
      isLocationAvailable: true,
      // Road ETA is only stated when routing service is active; straight-line does not invent ETA
      roadEta: null,
    );
  }

  /// Calculate distance from an operational responder position to an incident
  static ProximityDistanceResult calculateResponderProximity({
    required double? responderLat,
    required double? responderLon,
    required double? incidentLat,
    required double? incidentLon,
    String? responderName,
  }) {
    final name = responderName ?? 'Assigned Responder';

    if (responderLat == null ||
        responderLon == null ||
        incidentLat == null ||
        incidentLon == null ||
        (responderLat == 0.0 && responderLon == 0.0) ||
        (incidentLat == 0.0 && incidentLon == 0.0)) {
      return ProximityDistanceResult(
        distanceKm: null,
        formattedDistance: 'LOCATION_UNAVAILABLE',
        stationName: name,
        stationCoords: responderLat != null && responderLon != null
            ? '${responderLat.toStringAsFixed(4)}, ${responderLon.toStringAsFixed(4)}'
            : 'UNAVAILABLE',
        isLocationAvailable: false,
      );
    }

    final dist = calculateHaversineKm(
      responderLat,
      responderLon,
      incidentLat,
      incidentLon,
    );

    return ProximityDistanceResult(
      distanceKm: dist,
      formattedDistance: '${dist.toStringAsFixed(2)} km (Straight-line)',
      stationName: name,
      stationCoords: '${responderLat.toStringAsFixed(4)}, ${responderLon.toStringAsFixed(4)}',
      isLocationAvailable: true,
      roadEta: null,
    );
  }

  /// Calculate distance from administrator's current authorized position to the incident
  static ProximityDistanceResult calculateAdminProximity({
    required double? adminLat,
    required double? adminLon,
    required double? incidentLat,
    required double? incidentLon,
  }) {
    if (adminLat == null ||
        adminLon == null ||
        incidentLat == null ||
        incidentLon == null ||
        (adminLat == 0.0 && adminLon == 0.0) ||
        (incidentLat == 0.0 && incidentLon == 0.0)) {
      return const ProximityDistanceResult(
        distanceKm: null,
        formattedDistance: 'LOCATION_UNAVAILABLE',
        stationName: 'Administrator Position',
        stationCoords: 'UNAVAILABLE',
        isLocationAvailable: false,
      );
    }

    final dist = calculateHaversineKm(
      adminLat,
      adminLon,
      incidentLat,
      incidentLon,
    );

    return ProximityDistanceResult(
      distanceKm: dist,
      formattedDistance: '${dist.toStringAsFixed(2)} km (Straight-line)',
      stationName: 'Administrator Current Position',
      stationCoords: '${adminLat.toStringAsFixed(4)}, ${adminLon.toStringAsFixed(4)}',
      isLocationAvailable: true,
      roadEta: null,
    );
  }

  /// Check whether GPS coordinates are stale (> 15 minutes old)
  static bool isLocationStale(DateTime? timestamp) {
    if (timestamp == null) return true;
    final diff = DateTime.now().difference(timestamp);
    return diff.inMinutes > 15;
  }
}
