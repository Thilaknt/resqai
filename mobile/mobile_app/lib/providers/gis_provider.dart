import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/gis_overview_model.dart';
import '../models/incident_report_model.dart';
import '../models/shelter_model.dart';
import '../models/risk_zone_model.dart';
import '../services/api_service.dart';
import '../services/realtime_service.dart';
import '../services/local_storage_service.dart';
import 'dashboard_provider.dart';

enum GisFilter { all, incidents, services, responders, shelters, riskZones }

class GisProvider extends ChangeNotifier {
  GisOverviewModel? _overview;
  bool _isLoading = false;
  String? _error;
  DateTime? _lastSyncTime;
  Timer? _periodicSyncTimer;
  StreamSubscription? _wsIncidentSubscription;

  GisFilter _selectedFilter = GisFilter.all;
  dynamic _selectedItem; // AdminNode | EmergencyServiceNode | ResponderNode | ShelterModel | RiskZoneModel | IncidentReportModel
  Map<String, dynamic>? _activeRelationship;
  bool _isLoadingRelationship = false;

  // Active Incidents layer (from cache or API)
  List<IncidentReportModel> _activeIncidents = [];
  bool _isSyncInProgress = false;

  GisProvider() {
    _initDefaultGis();
    _initRealtimeStream();
  }


  // Getters
  GisOverviewModel? get overview => _overview;
  bool get isLoading => _isLoading;
  bool get isSyncInProgress => _isSyncInProgress;
  String? get error => _error;
  DateTime? get lastSyncTime => _lastSyncTime;
  GisFilter get selectedFilter => _selectedFilter;
  bool get isPeriodicSyncActive => _periodicSyncTimer != null && _periodicSyncTimer!.isActive;
  dynamic get selectedItem => _selectedItem;
  Map<String, dynamic>? get activeRelationship => _activeRelationship;
  bool get isLoadingRelationship => _isLoadingRelationship;
  List<IncidentReportModel> get activeIncidents => _activeIncidents;

  List<EmergencyServiceNode> get services => _overview?.services ?? GisOverviewModel.defaultServices;
  List<ResponderNode> get responders => _overview?.responders ?? GisOverviewModel.defaultResponders;
  AdminNode get admin => _overview?.admin ?? GisOverviewModel.defaultAdmin;
  List<ShelterModel> get shelters => _overview?.shelters ?? [];
  List<RiskZoneModel> get riskZones => _overview?.riskZones ?? [];

  void _initDefaultGis() {
    _overview = GisOverviewModel(
      admin: GisOverviewModel.defaultAdmin,
      reference: const {
        'name': 'Tiptur, Karnataka',
        'latitude': 13.2555,
        'longitude': 76.4777,
      },
      services: GisOverviewModel.defaultServices,
      responders: GisOverviewModel.defaultResponders,
      riskZones: [],
      shelters: [],
    );
  }

  void setFilter(GisFilter filter) {
    _selectedFilter = filter;
    notifyListeners();
  }

  void selectItem(dynamic item) {
    _selectedItem = item;
    notifyListeners();
  }

  void clearSelection() {
    _selectedItem = null;
    _activeRelationship = null;
    notifyListeners();
  }

  void _initRealtimeStream() {
    try {
      final realtime = RealtimeService();
      _wsIncidentSubscription = realtime.incidentEvents.listen((eventData) {
        debugPrint('📡 Realtime incident event received in GisProvider');
        final incData = eventData['incident'] as Map<String, dynamic>?;
        if (incData != null) {
          final incModel = IncidentReportModel.fromMap(incData);
          final existingIdx = _activeIncidents.indexWhere((i) =>
              i.id == incModel.id ||
              (incModel.clientIncidentId.isNotEmpty && i.clientIncidentId == incModel.clientIncidentId));
          if (existingIdx != -1) {
            _activeIncidents[existingIdx] = incModel;
          } else {
            _activeIncidents.insert(0, incModel);
          }
          notifyListeners();
        }
      });
    } catch (e) {
      debugPrint('⚠️ GisProvider realtime listener note: $e');
    }
  }

  /// Start periodic background REST polling (every 15s) for live map synchronization
  void startPeriodicSync({Duration interval = const Duration(seconds: 15), String? token}) {
    _periodicSyncTimer?.cancel();
    _periodicSyncTimer = Timer.periodic(interval, (_) {
      fetchGisOverview(token: token, isSilent: true);
    });
  }

  /// Stop background polling
  void stopPeriodicSync() {
    _periodicSyncTimer?.cancel();
    _periodicSyncTimer = null;
  }

  @override
  void dispose() {
    _periodicSyncTimer?.cancel();
    _wsIncidentSubscription?.cancel();
    super.dispose();
  }

  /// Fetch authoritative GIS operational overview from backend
  Future<void> fetchGisOverview({String? token, bool isSilent = false}) async {
    if (_isSyncInProgress) {
      debugPrint('⏭️ GIS overview sync already in progress, skipping overlapping poll');
      return;
    }
    _isSyncInProgress = true;

    if (!isSilent) {
      _isLoading = true;
      _error = null;
      notifyListeners();
    }

    bool hasChanges = false;
    try {
      try {
        final data = await ApiService.getGisOverview(token: token);
        if (_overview == null || _overview!.services.length != data.services.length) {
          hasChanges = true;
        }
        _overview = data;
        _lastSyncTime = DateTime.now();
      } catch (e) {
        debugPrint('⚠️ Fetch GIS overview in GisProvider note: $e');
      }

      // Also fetch predictive spatial risk zones if not already populated
      if (_overview == null || _overview!.riskZones.isEmpty) {
        try {
          final pZones = await ApiService.getPredictiveRiskZones(token: token);
          if (pZones != null && pZones.isNotEmpty) {
            final converted = pZones.map((z) => RiskZoneModel.fromMap(z)).toList();
            _overview = _overview?.copyWith(riskZones: converted) ??
                GisOverviewModel(
                  admin: GisOverviewModel.defaultAdmin,
                  reference: const {'name': 'Tiptur, Karnataka', 'latitude': 13.2555, 'longitude': 76.4777},
                  services: GisOverviewModel.defaultServices,
                  responders: GisOverviewModel.defaultResponders,
                  riskZones: converted,
                  shelters: [],
                );
            hasChanges = true;
          }
        } catch (e) {
          debugPrint('⚠️ Fetch predictive risk zones in GisProvider note: $e');
        }
      }

      // Also fetch live incidents for the map layer (server + offline queue)
      try {
        final incidents = await ApiService.getIncidentReports(token: token);
        
        // Merge locally queued incidents from device WAL so offline incidents are visible on GIS
        final offlineQueueItems = await LocalStorageService.getPendingOfflineQueueItems(type: 'incident_report');
        final localIncidents = <IncidentReportModel>[];
        for (final item in offlineQueueItems) {
          final payload = item['payload'] as Map<String, dynamic>?;
          if (payload != null) {
            final model = IncidentReportModel.fromMap(payload, item['id']?.toString());
            localIncidents.add(model);
          }
        }

        final combined = DashboardProvider.deduplicateIncidents([...incidents, ...localIncidents]);
        if (_activeIncidents.length != combined.length) {
          hasChanges = true;
        } else {
          for (int i = 0; i < combined.length; i++) {
            if (_activeIncidents[i].id != combined[i].id || _activeIncidents[i].status != combined[i].status) {
              hasChanges = true;
              break;
            }
          }
        }
        _activeIncidents = combined;
      } catch (e) {
        debugPrint('⚠️ Fetch incidents note: $e');
      }
    } catch (e) {
      _error = 'Could not fetch live GIS data. Using demonstration baseline: $e';
      debugPrint('⚠️ GisProvider error: $e');
      hasChanges = true;
    } finally {
      _isSyncInProgress = false;
      _isLoading = false;
      if (!isSilent || hasChanges) {
        notifyListeners();
      }
    }
  }

  /// Fetch geographic relationship for a given incident
  Future<void> fetchRelationshipForIncident(String incidentId, {String? token}) async {
    _isLoadingRelationship = true;
    notifyListeners();

    try {
      final rel = await ApiService.getGisRelationship(incidentId: incidentId, token: token);
      _activeRelationship = rel;
    } catch (e) {
      debugPrint('⚠️ Relationship fetch note: $e');
    } finally {
      _isLoadingRelationship = false;
      notifyListeners();
    }
  }

  /// Launch external turn-by-turn navigation via Google Maps
  Future<bool> launchGoogleMapsNavigation(double lat, double lng) async {
    final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint('⚠️ Google Maps launch error: $e');
    }
    return false;
  }

  /// Launch native telephone dialer
  Future<bool> launchPhoneCall(String phone) async {
    final cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri.parse('tel:$cleanPhone');
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri);
      }
    } catch (e) {
      debugPrint('⚠️ Phone launch error: $e');
    }
    return false;
  }
}
