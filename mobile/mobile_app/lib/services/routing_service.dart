import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'api_service.dart';
import 'operational_geospatial_service.dart';

/// Result of a verified road routing calculation — Phase 6.0
class RoadRouteResult {
  final String status; // 'OK', 'ROUTING_NOT_CONFIGURED', 'ROUTING_UNAVAILABLE', 'LOCATION_UNAVAILABLE'
  final double? roadDistanceKm;
  final double? durationMinutes;
  final String formattedEta;
  final String provider;
  final DateTime? calculatedAt;
  final dynamic geometry; // GeoJSON or polyline points if available
  final String? error;
  final double? straightLineKm;

  const RoadRouteResult({
    required this.status,
    this.roadDistanceKm,
    this.durationMinutes,
    required this.formattedEta,
    required this.provider,
    this.calculatedAt,
    this.geometry,
    this.error,
    this.straightLineKm,
  });

  bool get isSuccess => status == 'OK' && roadDistanceKm != null;

  Map<String, dynamic> toMap() => {
    'status': status,
    'roadDistanceKm': roadDistanceKm,
    'durationMinutes': durationMinutes,
    'formattedEta': formattedEta,
    'provider': provider,
    'calculatedAt': calculatedAt?.toIso8601String(),
    'error': error,
    'straightLineKm': straightLineKm,
  };

  factory RoadRouteResult.fromBackendJson(Map<String, dynamic> json, {double? straightLineKm}) {
    final routeData = json['roadRoute'] is Map ? json['roadRoute'] as Map<String, dynamic> : json;
    final status = routeData['status']?.toString() ?? 'ROUTING_UNAVAILABLE';
    final roadDist = routeData['roadDistanceKm'] != null ? (routeData['roadDistanceKm'] as num).toDouble() : null;
    final durMin = routeData['durationMinutes'] != null ? (routeData['durationMinutes'] as num).toDouble() : null;
    final formattedEta = routeData['formattedEta']?.toString() ?? (roadDist != null ? '${roadDist.toStringAsFixed(1)} km' : 'ROUTING_UNAVAILABLE');
    final provider = routeData['provider']?.toString() ?? 'OSRM_DRIVING';
    final calcAtStr = routeData['calculatedAt']?.toString();
    final calculatedAt = calcAtStr != null ? DateTime.tryParse(calcAtStr) : null;
    final straight = straightLineKm ?? (json['straightLineDistance'] is Map ? (json['straightLineDistance']['distanceKm'] as num?)?.toDouble() : null);

    return RoadRouteResult(
      status: status,
      roadDistanceKm: roadDist,
      durationMinutes: durMin,
      formattedEta: formattedEta,
      provider: provider,
      calculatedAt: calculatedAt ?? DateTime.now(),
      geometry: routeData['geometry'],
      error: routeData['error']?.toString(),
      straightLineKm: straight,
    );
  }
}

/// Route result combining straight-line and verified road metrics for an emergency station
class StationRouteResult {
  final String stationId;
  final String stationName;
  final String serviceCategory;
  final double stationLat;
  final double stationLon;
  final double? straightLineKm;
  final RoadRouteResult roadRoute;

  const StationRouteResult({
    required this.stationId,
    required this.stationName,
    required this.serviceCategory,
    required this.stationLat,
    required this.stationLon,
    this.straightLineKm,
    required this.roadRoute,
  });
}

/// Operational Road Routing Adapter for ResQ AI — Phase 6.0
/// 
/// Strictly adheres to Phase 6.0 routing principles:
/// 1. Provides road distance, estimated travel time (ETA), route geometry, timestamp, and provider.
/// 2. Calculates routes separately for each station/responder unit using their authorized coordinates.
/// 3. Always keeps straight-line distance available as a separately labelled measurement.
/// 4. Never invents routes or ETAs when the routing provider is unavailable or offline.
/// 5. Gracefully handles network timeouts, unconfigured states, and invalid coordinates.
class RoutingService {
  static const String defaultOsrmUrl = 'https://router.project-osrm.org';
  static const Duration timeoutDuration = Duration(seconds: 4);

  /// Haversine straight-line distance calculation
  static double calculateHaversineKm(double lat1, double lon1, double lat2, double lon2) {
    return OperationalGeospatialService.calculateHaversineKm(lat1, lon1, lat2, lon2);
  }

  /// Calculate verified road route between two geographical coordinates
  static Future<RoadRouteResult> calculateRoadRoute({
    required double? startLat,
    required double? startLng,
    required double? destLat,
    required double? destLng,
    String? serviceType,
    Future<RoadRouteResult> Function()? mockFn,
  }) async {
    if (mockFn != null) return await mockFn();

    // 1. Validate coordinates presence and bounds
    if (startLat == null || startLng == null || destLat == null || destLng == null ||
        (startLat == 0.0 && startLng == 0.0) || (destLat == 0.0 && destLng == 0.0) ||
        startLat < -90 || startLat > 90 || destLat < -90 || destLat > 90 ||
        startLng < -180 || startLng > 180 || destLng < -180 || destLng > 180) {
      return RoadRouteResult(
        status: 'LOCATION_UNAVAILABLE',
        roadDistanceKm: null,
        durationMinutes: null,
        formattedEta: 'LOCATION_UNAVAILABLE',
        provider: 'OSRM_DRIVING',
        calculatedAt: DateTime.now(),
        error: 'Location coordinates missing or invalid (0.0, 0.0), or out of geographical bounds',
        straightLineKm: null,
      );
    }

    // 1b. On-scene check: identical coordinates (unit already at destination)
    if (startLat == destLat && startLng == destLng) {
      return RoadRouteResult(
        status: 'OK',
        roadDistanceKm: 0.0,
        durationMinutes: 0.0,
        formattedEta: 'On Scene (0.0 km)',
        provider: 'OSRM_DRIVING',
        calculatedAt: DateTime.now(),
        geometry: {'type': 'Point', 'coordinates': [startLng, startLat]},
        straightLineKm: 0.0,
      );
    }

    final straightLineKm = double.parse(calculateHaversineKm(startLat, startLng, destLat, destLng).toStringAsFixed(2));

    // 2. Attempt Express Backend Routing Route (POST /api/routing/route)
    try {
      final backendUrl = Uri.parse('${ApiService.baseUrl}/routing/route');
      final response = await http.post(
        backendUrl,
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'startLat': startLat,
          'startLng': startLng,
          'destLat': destLat,
          'destLng': destLng,
          'serviceType': serviceType ?? 'GENERAL',
        }),
      ).timeout(timeoutDuration);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data is Map<String, dynamic>) {
          return RoadRouteResult.fromBackendJson(data, straightLineKm: straightLineKm);
        }
      }
    } catch (backendErr) {
      debugPrint('ℹ️ Express backend routing unreachable, falling back to direct OSRM: $backendErr');
    }

    // 3. Fallback: Query OSRM directly with strict timeout
    try {
      // OSRM format: lon,lat;lon,lat
      final osrmUrl = Uri.parse('$defaultOsrmUrl/route/v1/driving/$startLng,$startLat;$destLng,$destLat?overview=full&geometries=geojson');
      final response = await http.get(
        osrmUrl,
        headers: {'User-Agent': 'ResQ-AI-Mobile-Client/1.0'},
      ).timeout(timeoutDuration);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['code'] == 'Ok' && data['routes'] != null && (data['routes'] as List).isNotEmpty) {
          final primary = data['routes'][0];
          final meters = (primary['distance'] as num).toDouble();
          final seconds = (primary['duration'] as num).toDouble();
          final roadKm = double.parse((meters / 1000).toStringAsFixed(2));
          final durationMins = double.parse((seconds / 60).toStringAsFixed(1));
          final roundedMins = math.max(1, durationMins.round());

          return RoadRouteResult(
            status: 'OK',
            roadDistanceKm: roadKm,
            durationMinutes: durationMins,
            formattedEta: '$roundedMins mins (Road: $roadKm km)',
            provider: 'OSRM_DRIVING',
            calculatedAt: DateTime.now(),
            geometry: primary['geometry'],
            straightLineKm: straightLineKm,
          );
        }
      }
    } catch (osrmErr) {
      debugPrint('⚠️ Direct OSRM routing query failed: $osrmErr');
    }

    // 4. Provider Unavailable: Truthfully report ROUTING_UNAVAILABLE, keep straight-line distance, NEVER invent ETAs
    return RoadRouteResult(
      status: 'ROUTING_UNAVAILABLE',
      roadDistanceKm: null,
      durationMinutes: null,
      formattedEta: 'ROUTING_UNAVAILABLE',
      provider: 'OSRM_DRIVING',
      calculatedAt: DateTime.now(),
      error: 'Routing provider unavailable or network timed out (> 4000ms)',
      straightLineKm: straightLineKm,
    );
  }

  /// Calculate routes for all operational emergency stations to an incident
  static Future<List<StationRouteResult>> calculateAllStationRoutes({
    required double? incidentLat,
    required double? incidentLon,
    Future<List<StationRouteResult>> Function()? mockFn,
  }) async {
    if (mockFn != null) return await mockFn();

    final stations = OperationalGeospatialService.stations.values.toList();
    final List<StationRouteResult> results = [];

    for (final station in stations) {
      final straightLine = (incidentLat != null && incidentLon != null && incidentLat != 0.0 && incidentLon != 0.0)
          ? double.parse(calculateHaversineKm(station.latitude, station.longitude, incidentLat, incidentLon).toStringAsFixed(2))
          : null;

      final routeResult = await calculateRoadRoute(
        startLat: station.latitude,
        startLng: station.longitude,
        destLat: incidentLat,
        destLng: incidentLon,
        serviceType: station.serviceCategory,
      );

      results.add(StationRouteResult(
        stationId: station.stationId,
        stationName: station.stationName,
        serviceCategory: station.serviceCategory,
        stationLat: station.latitude,
        stationLon: station.longitude,
        straightLineKm: straightLine,
        roadRoute: routeResult,
      ));
    }

    return results;
  }
}
