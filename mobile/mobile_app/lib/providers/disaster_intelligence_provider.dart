import 'dart:async';
import 'package:flutter/foundation.dart';
import '../repositories/disaster_repository.dart';
import '../services/location_service.dart';
import '../services/local_storage_service.dart';
import '../models/disaster_alert_model.dart';
import '../models/weather_model.dart';
import '../models/risk_zone_model.dart';
import '../models/shelter_model.dart';
import '../models/notification_model.dart';
import '../services/api_service.dart';
import 'notification_provider.dart';

enum LocationRiskStatus {
  outside,
  near,
  inside,
}

class DisasterIntelligenceProvider extends ChangeNotifier {
  final DisasterRepository _repository = const DisasterRepository();

  // Location State
  double _latitude = 13.2650; // Default Tiptur / Tumakuru monitoring zone
  double _longitude = 76.4760;
  String _locationName = 'Tiptur Disaster Monitoring Sector';
  bool _hasLocationPermission = false;
  bool _isLocationLoading = false;
  String? _locationError;

  // Data States
  List<DisasterAlertModel> _alerts = [];
  WeatherModel? _weather;
  List<RiskZoneModel> _riskZones = [];
  List<RiskZoneModel> _matchedRiskZones = [];
  List<ShelterModel> _shelters = [];

  // Spatial Risk Evaluation
  LocationRiskStatus _riskStatus = LocationRiskStatus.outside;
  RiskZoneModel? _primaryRiskZone;
  double _distanceToNearestRiskZoneKm = 999.0;
  String _riskAdvisory = 'You are currently outside all active disaster risk zones.';
  Map<String, dynamic>? _predictiveRiskOverview;

  // Status & Caching
  bool _isLoading = false;
  bool _isRefreshing = false;
  bool _isOffline = false;
  bool _isServingFromCache = false;
  DateTime? _lastUpdated;
  String? _errorMessage;

  // Notification deduplication set
  final Set<String> _syncedAlertIds = {};

  // Getters - Location
  double get latitude => _latitude;
  double get longitude => _longitude;
  String get locationName => _locationName;
  bool get hasLocationPermission => _hasLocationPermission;
  bool get isLocationLoading => _isLocationLoading;
  String? get locationError => _locationError;

  // Getters - Alerts
  List<DisasterAlertModel> get allAlerts => _alerts;
  List<DisasterAlertModel> get activeAlerts {
    final active = _alerts.where((a) => a.isActive).toList();
    // Sort prioritized: CRITICAL -> WARNING -> ADVISORY -> INFO
    active.sort((a, b) => _severityScore(b.severity).compareTo(_severityScore(a.severity)));
    return active;
  }
  List<DisasterAlertModel> get expiredAlerts => _alerts.where((a) => a.isExpired).toList();
  List<DisasterAlertModel> get sachetCapAlerts => _alerts.where((a) => a.isExternalCap).toList();
  int get criticalAlertsCount => activeAlerts.where((a) => a.isCritical).length;

  // Getters - Weather
  WeatherModel? get weather => _weather;

  // Getters - Risk Zones
  List<RiskZoneModel> get allRiskZones => _riskZones;
  List<RiskZoneModel> get matchedRiskZones => _matchedRiskZones;
  LocationRiskStatus get riskStatus => _riskStatus;
  RiskZoneModel? get primaryRiskZone => _primaryRiskZone;
  double get distanceToNearestRiskZoneKm => _distanceToNearestRiskZoneKm;
  String get riskAdvisory => _riskAdvisory;
  Map<String, dynamic>? get predictiveRiskOverview => _predictiveRiskOverview;

  // Getters - Shelters
  List<ShelterModel> get shelters => _shelters;
  List<ShelterModel> get sheltersSortedByDistance {
    final list = List<ShelterModel>.from(_shelters);
    list.sort((a, b) => a.distanceFrom(_latitude, _longitude).compareTo(b.distanceFrom(_latitude, _longitude)));
    return list;
  }
  int get totalAvailableCapacity => _shelters
      .where((s) => s.status != 'CLOSED' && s.status != 'FULL')
      .fold(0, (sum, s) => sum + s.availableSpots);
  int get operationalSheltersCount => _shelters.where((s) => s.status == 'OPERATIONAL').length;

  // Getters - Metadata
  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  bool get isOffline => _isOffline;
  bool get isServingFromCache => _isServingFromCache;
  DateTime? get lastUpdated => _lastUpdated;
  String? get errorMessage => _errorMessage;

  String? get staleWarning {
    if (!_isServingFromCache || _lastUpdated == null) return null;
    final diff = DateTime.now().difference(_lastUpdated!);
    if (diff.inHours > 0) {
      return 'Displaying cached data from ${diff.inHours}h ago (network offline)';
    } else if (diff.inMinutes > 0) {
      return 'Displaying cached data from ${diff.inMinutes}m ago';
    }
    return 'Displaying cached offline data';
  }

  int _severityScore(String severity) {
    switch (severity.toUpperCase()) {
      case 'CRITICAL':
      case 'SEVERE':
        return 4;
      case 'WARNING':
      case 'HIGH':
        return 3;
      case 'ADVISORY':
      case 'MODERATE':
        return 2;
      case 'INFO':
      case 'LOW':
        return 1;
      default:
        return 0;
    }
  }

  /// Initialize and load all intelligence feeds
  Future<void> initializeIntelligence({NotificationProvider? notificationProvider}) async {
    _isLoading = true;
    notifyListeners();

    await _acquireLocation();
    await refreshAllIntelligence(notificationProvider: notificationProvider);

    _isLoading = false;
    notifyListeners();
  }

  /// Acquire GPS location with safe fallback
  Future<void> _acquireLocation() async {
    _isLocationLoading = true;
    notifyListeners();

    try {
      final loc = await LocationService.getCurrentLocation();
      if (loc != null) {
        _latitude = loc.latitude;
        _longitude = loc.longitude;
        _hasLocationPermission = true;
        _locationError = null;
        
        final name = await LocationService.getAddressFromCoordinates(_latitude, _longitude);
        if (name.isNotEmpty) {
          _locationName = name;
        }
      } else {
        _hasLocationPermission = false;
        _locationError = 'GPS permission unavailable. Using central disaster sector.';
      }
    } catch (e) {
      _hasLocationPermission = false;
      _locationError = 'Unable to determine GPS location: $e';
    } finally {
      _isLocationLoading = false;
      notifyListeners();
    }
  }

  /// Refresh all before-disaster intelligence streams
  Future<void> refreshAllIntelligence({NotificationProvider? notificationProvider}) async {
    _isRefreshing = true;
    _errorMessage = null;
    notifyListeners();

    bool anyNetworkSuccess = false;

    // 1. Fetch Official Alerts & SACHET CAP
    try {
      final alertsResult = await _repository.getDisasterAlerts();
      if (alertsResult.isNotEmpty) {
        _alerts = alertsResult;
        anyNetworkSuccess = true;
      }
    } catch (e) {
      debugPrint('⚠️ Alerts intelligence fetch error: $e');
    }

    // 2. Fetch Open-Meteo Weather Telemetry
    try {
      final weatherResult = await _repository.getWeather(
        latitude: _latitude,
        longitude: _longitude,
      );
      if (weatherResult != null) {
        _weather = weatherResult;
        anyNetworkSuccess = true;
      }
    } catch (e) {
      debugPrint('⚠️ Weather intelligence fetch error: $e');
    }

    // 3. Fetch Spatial Risk Zones & Spatial Check
    try {
      final zonesResult = await _repository.getRiskZones();
      if (zonesResult.isNotEmpty) {
        _riskZones = zonesResult;
        anyNetworkSuccess = true;
      } else {
        // Fallback to Express predictive risk zones
        final pZones = await ApiService.getPredictiveRiskZones();
        if (pZones != null && pZones.isNotEmpty) {
          _riskZones = pZones.map((z) => RiskZoneModel.fromMap(z)).toList();
          anyNetworkSuccess = true;
        }
      }

      // Query authoritative spatial check
      final spatialMatch = await _repository.checkSpatialRisk(
        latitude: _latitude,
        longitude: _longitude,
      );
      _matchedRiskZones = spatialMatch;
    } catch (e) {
      debugPrint('⚠️ Risk zones fetch error: $e');
    }

    // 3b. Fetch Express Predictive Disaster Intelligence Telemetry & Risk Overview
    try {
      final pOverview = await ApiService.getPredictiveRiskOverview(
        latitude: _latitude,
        longitude: _longitude,
      );
      if (pOverview != null) {
        _predictiveRiskOverview = pOverview;
        anyNetworkSuccess = true;
      }
    } catch (e) {
      debugPrint('⚠️ Predictive intelligence telemetry fetch note: $e');
    }

    // Evaluate Risk Zone Proximity (authoritative + local perimeter check)
    _evaluateSpatialRisk();

    // 4. Fetch Emergency Shelters
    try {
      final sheltersResult = await _repository.getShelters();
      if (sheltersResult.isNotEmpty) {
        _shelters = sheltersResult;
        anyNetworkSuccess = true;
      }
    } catch (e) {
      debugPrint('⚠️ Shelters fetch error: $e');
    }

    // Cache evaluation
    if (anyNetworkSuccess) {
      _isOffline = false;
      _isServingFromCache = false;
      _lastUpdated = DateTime.now();
    } else {
      _isOffline = true;
      _isServingFromCache = true;
      await _loadLastUpdatedTimestamp();
    }

    // 5. Integrate Critical Disaster Alerts into Notifications (Feature 8)
    if (notificationProvider != null) {
      syncCriticalAlertsToNotifications(notificationProvider);
    }

    _isRefreshing = false;
    notifyListeners();
  }

  /// Evaluates whether the user is INSIDE, NEAR, or OUTSIDE risk zones
  void _evaluateSpatialRisk() {
    if (_matchedRiskZones.isNotEmpty) {
      // Authoritative backend match confirmed
      _riskStatus = LocationRiskStatus.inside;
      _primaryRiskZone = _matchedRiskZones.first;
      _distanceToNearestRiskZoneKm = 0.0;
      _riskAdvisory = '⚠️ WARNING: You are inside the active "${_primaryRiskZone!.name}" risk zone (${_primaryRiskZone!.severity} severity). Please consider moving to an evacuation shelter.';
      return;
    }

    // If backend match was empty, evaluate locally against loaded zones
    RiskZoneModel? nearest;
    double minDistance = 999.0;
    bool foundInside = false;

    for (final zone in _riskZones.where((z) => z.active)) {
      final dist = zone.distanceFrom(_latitude, _longitude);
      if (dist <= zone.radiusKm) {
        foundInside = true;
        nearest = zone;
        minDistance = 0.0;
        break;
      } else {
        final perimeterDist = dist - zone.radiusKm;
        if (perimeterDist < minDistance) {
          minDistance = perimeterDist;
          nearest = zone;
        }
      }
    }

    if (foundInside && nearest != null) {
      _riskStatus = LocationRiskStatus.inside;
      _primaryRiskZone = nearest;
      _distanceToNearestRiskZoneKm = 0.0;
      _riskAdvisory = '⚠️ ALERT: You are within the active boundary of "${nearest.name}" (${nearest.severity} severity). Evacuate or seek designated shelter.';
    } else if (nearest != null && minDistance <= 3.0) {
      // Within 3km of risk perimeter
      _riskStatus = LocationRiskStatus.near;
      _primaryRiskZone = nearest;
      _distanceToNearestRiskZoneKm = minDistance;
      _riskAdvisory = '⚡ CAUTION: You are ${minDistance.toStringAsFixed(1)} km from "${nearest.name}" (${nearest.severity} hazard). Stay alert and monitor official updates.';
    } else {
      _riskStatus = LocationRiskStatus.outside;
      _primaryRiskZone = nearest;
      _distanceToNearestRiskZoneKm = minDistance;
      _riskAdvisory = '✅ SAFE: You are currently outside all recognized disaster hazard zones.';
    }
  }

  /// Retrieve last-updated cache timestamps from LocalStorageService
  Future<void> _loadLastUpdatedTimestamp() async {
    final tsStr = await LocalStorageService.getCachedData('disaster_alerts_last_updated');
    if (tsStr != null) {
      _lastUpdated = DateTime.tryParse(tsStr.toString()) ?? DateTime.now();
    }
  }

  /// Sync critical disaster alerts into existing NotificationProvider (Feature 8)
  void syncCriticalAlertsToNotifications(NotificationProvider notifProvider) {
    for (final alert in activeAlerts) {
      if ((alert.isCritical || alert.isWarning) && !_syncedAlertIds.contains(alert.id)) {
        _syncedAlertIds.add(alert.id);
        
        final notif = NotificationModel(
          id: 'disaster_${alert.id}',
          userId: 'current_user',
          title: '🚨 ${alert.title}',
          body: alert.message.isNotEmpty ? alert.message : (alert.instruction ?? 'Emergency alert issued for your area.'),
          type: 'DISASTER_ALERT',
          createdAt: alert.issuedAt ?? alert.createdAt,
          isRead: false,
        );

        notifProvider.addNotification(notif);
      }
    }
  }
}
