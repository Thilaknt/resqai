import 'package:geolocator/geolocator.dart';
import 'package:flutter/material.dart';
import 'map_service.dart';

/// Structured location capture result distinguishing live GPS from stale or unavailable locations
class LocationSnapshot {
  final double? latitude;
  final double? longitude;
  final double? accuracy;
  final DateTime? timestamp;
  final bool isStale;
  final bool isAvailable;

  const LocationSnapshot({
    this.latitude,
    this.longitude,
    this.accuracy,
    this.timestamp,
    this.isStale = false,
    this.isAvailable = true,
  });

  const LocationSnapshot.unavailable()
      : latitude = null,
        longitude = null,
        accuracy = null,
        timestamp = null,
        isStale = false,
        isAvailable = false;

  bool get isLiveGps =>
      isAvailable &&
      !isStale &&
      latitude != null &&
      longitude != null &&
      !(latitude == 0.0 && longitude == 0.0);

  String get displayStatus {
    if (!isAvailable ||
        latitude == null ||
        longitude == null ||
        (latitude == 0.0 && longitude == 0.0)) {
      return 'Location Unavailable';
    }
    if (isStale) {
      return 'Cached Location (Stale)';
    }
    return 'Live GPS (±${accuracy?.toStringAsFixed(1) ?? "15"}m)';
  }
}

class LocationService {
  static final LocationService _instance = LocationService._internal();

  factory LocationService() {
    return _instance;
  }

  LocationService._internal();

  /// Check and request location permissions
  static Future<bool> requestLocationPermission() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          debugPrint('⚠️ Location permission denied');
          return false;
        }
      }
      
      if (permission == LocationPermission.deniedForever) {
        await Geolocator.openLocationSettings();
        return false;
      }
      
      return true;
    } catch (e) {
      debugPrint('❌ Location permission error: $e');
      return false;
    }
  }

  /// Get best available location without fabricating coordinates:
  /// 1. Attempts fresh high-accuracy GPS within timeout.
  /// 2. If fresh acquisition fails, falls back to last known position (labeled stale).
  /// 3. If neither is available, returns LocationSnapshot.unavailable().
  static Future<LocationSnapshot> getBestAvailableLocation({
    Duration freshTimeout = const Duration(seconds: 8),
  }) async {
    try {
      final hasPermission = await requestLocationPermission();
      if (!hasPermission) {
        return const LocationSnapshot.unavailable();
      }

      // 1. Fresh GPS coordinates
      try {
        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: freshTimeout,
        );
        if (!(position.latitude == 0.0 && position.longitude == 0.0)) {
          return LocationSnapshot(
            latitude: position.latitude,
            longitude: position.longitude,
            accuracy: position.accuracy,
            timestamp: position.timestamp,
            isStale: false,
            isAvailable: true,
          );
        }
      } catch (freshErr) {
        debugPrint('⚠️ Fresh GPS timed out/failed ($freshErr), falling back to cached location');
      }

      // 2. Cached/last known location (marked stale)
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null && !(lastKnown.latitude == 0.0 && lastKnown.longitude == 0.0)) {
        return LocationSnapshot(
          latitude: lastKnown.latitude,
          longitude: lastKnown.longitude,
          accuracy: lastKnown.accuracy,
          timestamp: lastKnown.timestamp,
          isStale: true,
          isAvailable: true,
        );
      }
    } catch (e) {
      debugPrint('❌ Best available location error: $e');
    }

    return const LocationSnapshot.unavailable();
  }

  /// Get current location
  static Future<({double latitude, double longitude})?> getCurrentLocation() async {
    try {
      final hasPermission = await requestLocationPermission();
      if (!hasPermission) return null;

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 30),
      );

      return (latitude: position.latitude, longitude: position.longitude);
    } catch (e) {
      debugPrint('❌ Get location error: $e');
      return null;
    }
  }

  /// Get last known location (faster)
  static Future<({double latitude, double longitude})?> getLastKnownLocation() async {
    try {
      final position = await Geolocator.getLastKnownPosition();
      
      if (position != null) {
        return (latitude: position.latitude, longitude: position.longitude);
      }
      
      // Fallback to current location
      return await getCurrentLocation();
    } catch (e) {
      debugPrint('❌ Get last known location error: $e');
      return null;
    }
  }

  /// Stream of location updates
  static Stream<({double latitude, double longitude})> getLocationStream({
    Duration updateInterval = const Duration(seconds: 10),
  }) {
    return Geolocator.getPositionStream(
      locationSettings: LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 100, // Update every 100 meters
        timeLimit: updateInterval,
      ),
    ).map((position) => (latitude: position.latitude, longitude: position.longitude));
  }

  /// Calculate distance between two points in kilometers
  static double calculateDistance({
    required double lat1,
    required double lng1,
    required double lat2,
    required double lng2,
  }) {
    return Geolocator.distanceBetween(lat1, lng1, lat2, lng2) / 1000;
  }

  /// Check if location service is enabled
  static Future<bool> isLocationServiceEnabled() async {
    return await Geolocator.isLocationServiceEnabled();
  }

  /// Format coordinates for display
  static String formatCoordinates(double latitude, double longitude) {
    return '$latitude, $longitude';
  }

  /// Get readable address string from coordinates using OpenStreetMap Nominatim
  static Future<String> getAddressFromCoordinates(double latitude, double longitude) async {
    return await MapService.getAddressFromCoordinates(latitude, longitude);
  }
}
