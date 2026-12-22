import 'dart:async';
import 'package:flutter/material.dart';
import '../models/incident_report_model.dart';
import '../models/assignment_model.dart';
import '../models/gis_overview_model.dart';
import '../services/location_service.dart';
import '../services/api_service.dart';
import '../services/realtime_service.dart';
import '../services/local_storage_service.dart';

/// Operational Dashboard Provider for Administrator Command & Emergency Services
/// Manages live backend incident intake, agency assignments, GIS readiness,
/// candidate matching, authorized dispatch, and real-time polling synchronization.
class DashboardProvider extends ChangeNotifier {
  // ==================== LOCATION TELEMETRY ====================
  double _userLatitude = 0.0;
  double _userLongitude = 0.0;
  bool _isLocationLoading = false;
  String? _locationError;
  DateTime? _lastLocationUpdate;

  double get userLatitude => _userLatitude;
  double get userLongitude => _userLongitude;
  bool get isLocationLoading => _isLocationLoading;
  String? get locationError => _locationError;
  DateTime? get lastLocationUpdate => _lastLocationUpdate;

  String get formattedLocation {
    return LocationService.formatCoordinates(_userLatitude, _userLongitude);
  }

  // ==================== OPERATIONAL DATA STATE ====================
  List<IncidentReportModel> _incidents = [];
  List<IncidentReportModel> _locallyQueuedIncidents = [];
  bool _isLoadingIncidents = false;
  String? _incidentError;

  List<AssignmentModel> _assignments = [];
  bool _isLoadingAssignments = false;

  List<Map<String, dynamic>> _agencies = [];
  bool _isLoadingAgencies = false;

  List<Map<String, dynamic>> _responders = [];

  List<Map<String, dynamic>> _notifications = [];
  bool _isLoadingNotifications = false;

  GisOverviewModel? _gisOverview;
  bool _isLoadingGis = false;

  DateTime? _lastDataSync;
  int _lastSyncLatencyMs = 0;
  String _statusFilter = 'OPERATIONAL';
  String _severityFilter = 'ALL';

  // New incident detection & in-app banner alert
  IncidentReportModel? _newlyArrivedIncident;
  final Set<String> _knownIncidentIds = {};

  StreamSubscription? _incidentWsSub;
  StreamSubscription? _assignmentWsSub;
  Timer? _autoRefreshTimer;
  String? _activePollingToken;

  DashboardProvider() {
    _initRealtimeListeners();
  }

  // ==================== DEDUPLICATION ====================
  /// Deduplicate incidents representing the same logical emergency across Express & FastAPI
  static List<IncidentReportModel> deduplicateIncidents(List<IncidentReportModel> items) {
    final seenIds = <String>{};
    final seenClientKeys = <String>{};
    final result = <IncidentReportModel>[];

    for (final inc in items) {
      if (inc.clientIncidentId.isNotEmpty) {
        if (seenClientKeys.contains(inc.clientIncidentId)) continue;
        seenClientKeys.add(inc.clientIncidentId);
      }
      if (inc.id.isNotEmpty) {
        if (seenIds.contains(inc.id)) continue;
        seenIds.add(inc.id);
      }
      result.add(inc);
    }
    return result;
  }

  // ==================== GETTERS ====================
  List<IncidentReportModel> get incidents => List.unmodifiable(_incidents);
  List<IncidentReportModel> get locallyQueuedIncidents => List.unmodifiable(_locallyQueuedIncidents);
  bool get isLoadingIncidents => _isLoadingIncidents;
  String? get incidentError => _incidentError;

  List<AssignmentModel> get assignments => List.unmodifiable(_assignments);
  bool get isLoadingAssignments => _isLoadingAssignments;

  List<Map<String, dynamic>> get agencies => List.unmodifiable(_agencies);
  bool get isLoadingAgencies => _isLoadingAgencies;

  List<Map<String, dynamic>> get responders => List.unmodifiable(_responders);
  bool get hasBackendConnectionError => _incidentError != null;
  int get onlineRespondersCount => _responders.where((r) =>
    r['online_registered'] == true ||
    r['availability_status'] == 'AVAILABLE' ||
    r['availability_status'] == 'BUSY'
  ).length;
  int get onlineDevicesRespondersCount => _responders.where((r) => r['online_registered'] == true).length;

  List<Map<String, dynamic>> get notifications => List.unmodifiable(_notifications);
  bool get isLoadingNotifications => _isLoadingNotifications;

  GisOverviewModel? get gisOverview => _gisOverview;
  bool get isLoadingGis => _isLoadingGis;

  DateTime? get lastDataSync => _lastDataSync;
  int get lastSyncLatencyMs => _lastSyncLatencyMs;
  String get statusFilter => _statusFilter;
  String get severityFilter => _severityFilter;
  IncidentReportModel? get newlyArrivedIncident => _newlyArrivedIncident;
  bool get isPollingActive => _autoRefreshTimer != null && _autoRefreshTimer!.isActive;

  bool get isLoadingAny => _isLoadingIncidents || _isLoadingAssignments || _isLoadingAgencies;

  /// Authoritative operational emergencies excluding test/demo simulations
  List<IncidentReportModel> get operationalIncidents =>
      deduplicateIncidents(_incidents.where((i) => i.isOperational).toList());

  /// Historical test runs, simulator records, and automated test harnesses
  List<IncidentReportModel> get testDemoIncidents =>
      _incidents.where((i) => i.isDevelopmentOrTestRecord).toList();

  // Filtered incidents for Admin Command view (distinguishes server-confirmed, locally queued, and operational vs test/demo)
  List<IncidentReportModel> get filteredIncidents {
    if (_statusFilter == 'LOCALLY_QUEUED') {
      return _locallyQueuedIncidents;
    }
    if (_statusFilter == 'TEST_DEMO') {
      return testDemoIncidents;
    }
    if (_statusFilter == 'ALL') {
      return deduplicateIncidents([..._incidents, ..._locallyQueuedIncidents]);
    }

    // Default 'OPERATIONAL' and operational status filters operate strictly on genuine non-test incidents
    final combined = deduplicateIncidents([...operationalIncidents, ..._locallyQueuedIncidents]);
    return combined.where((inc) {
      if (_statusFilter != 'OPERATIONAL') {
        if (inc.status.toUpperCase() != _statusFilter.toUpperCase()) {
          return false;
        }
      }
      if (_severityFilter != 'ALL' && inc.severity.toUpperCase() != _severityFilter.toUpperCase()) {
        return false;
      }
      return true;
    }).toList();
  }

  // Filtered incidents relevant to specific emergency services (strictly operational + backend dispatch rules)
  List<IncidentReportModel> getIncidentsForAgency(String? agencyType) {
    final base = operationalIncidents;
    if (agencyType == null || agencyType.isEmpty) return base;

    final typeLower = agencyType.toLowerCase();
    return base.where((inc) {
      final incType = inc.incidentType.toUpperCase();
      final aiRes = inc.aiAnalysis?.requiredResources.map((r) => r.toUpperCase()).toList() ?? [];
      final reqSvc = inc.requiredServices.map((s) => s.toUpperCase()).toList();
      final officialMatch = inc.officialServices.where((s) => s['isRecommended'] == true).map((s) => (s['serviceType'] ?? '').toString().toUpperCase()).toList();
      final combinedServices = {...reqSvc, ...officialMatch};
      final desc = inc.description.toUpperCase();

      if (typeLower.contains('fire')) {
        if (combinedServices.contains('FIRE_RESCUE')) return true;
        return incType == 'FIRE' ||
               incType == 'BUILDING_COLLAPSE' ||
               incType == 'HAZMAT' ||
               incType == 'FLOOD' ||
               aiRes.contains('FIRE') ||
               aiRes.contains('FIRE_RESCUE') ||
               aiRes.contains('SEARCH_RESCUE') ||
               desc.contains('FIRE') ||
               desc.contains('SMOKE');
      } else if (typeLower.contains('medical') || typeLower.contains('ambulance') || typeLower.contains('ems')) {
        if (combinedServices.contains('MEDICAL')) return true;
        return incType == 'MEDICAL' ||
               incType == 'ROAD_ACCIDENT' ||
               incType == 'CASUALTY' ||
               aiRes.contains('MEDICAL') ||
               aiRes.contains('FIRST_AID') ||
               (inc.injuriesCount != null && inc.injuriesCount! > 0) ||
               desc.contains('INJUR') ||
               desc.contains('AMBULANCE');
      } else if (typeLower.contains('police') || typeLower.contains('traffic')) {
        if (combinedServices.contains('POLICE')) return true;
        return incType == 'ROAD_ACCIDENT' ||
               incType == 'SECURITY' ||
               incType == 'LAW_ENFORCEMENT' ||
               aiRes.contains('POLICE') ||
               desc.contains('POLICE');
      } else if (typeLower.contains('disaster') || typeLower.contains('sdrf') || typeLower.contains('ndrf')) {
        if (combinedServices.contains('DISASTER_MGMT')) return true;
        return incType == 'FLOOD' ||
               incType == 'EARTHQUAKE' ||
               incType == 'CYCLONE' ||
               incType == 'LANDSLIDE' ||
               incType == 'BUILDING_COLLAPSE' ||
               aiRes.contains('SEARCH_RESCUE');
      }
      return true;
    }).toList();
  }

  /// Filter assignments relevant to a specific emergency service agency
  List<AssignmentModel> getAssignmentsForAgency(String? agencyId, String? agencyType) {
    return _assignments.where((a) {
      if (agencyId != null && agencyId.isNotEmpty && a.agencyId == agencyId) {
        return true;
      }
      if (agencyType != null && agencyType.isNotEmpty) {
        final tLower = agencyType.toLowerCase();
        final aId = (a.agencyId ?? '').toUpperCase();
        final aName = (a.agencyName ?? '').toUpperCase();
        if (tLower.contains('fire') && (aId.contains('FIRE') || aName.contains('FIRE'))) return true;
        if ((tLower.contains('medical') || tLower.contains('ambulance') || tLower.contains('ems')) && (aId.contains('EMS') || aName.contains('HOSPITAL') || aName.contains('EMS'))) return true;
      }
      return false;
    }).toList();
  }

  // Operational metrics strictly derived from backend operational dataset
  int get totalIncidentsCount => operationalIncidents.length + _locallyQueuedIncidents.length;
  int get activeIncidentsCount => operationalIncidents.where((i) => i.status.toUpperCase() != 'RESOLVED' && i.status.toUpperCase() != 'CLOSED').length + _locallyQueuedIncidents.length;
  int get serverConfirmedCount => operationalIncidents.where((i) => i.status != 'LOCALLY_QUEUED').length;
  int get locallyQueuedCount => _locallyQueuedIncidents.length;
  int get criticalP1Count => ([...operationalIncidents, ..._locallyQueuedIncidents]).where((i) => i.severity == 'P1_CRITICAL').length;
  int get mediumP2P3Count => ([...operationalIncidents, ..._locallyQueuedIncidents]).where((i) => i.severity == 'P2_HIGH' || i.severity == 'P3_MODERATE').length;
  int get lowP4Count => ([...operationalIncidents, ..._locallyQueuedIncidents]).where((i) => i.severity == 'P4_LOW').length;
  int get awaitingDispatchCount => operationalIncidents.where((i) {
    final s = i.status.toUpperCase();
    return s == 'AWAITING_DISPATCH' || s == 'REPORTED' || s == 'NOTIFIED' || s == 'TRIAGED' || s == 'AWAITING_RESPONSE';
  }).length;
  int get activeAssignmentsCount => _assignments.where((a) {
    if (a.isResolved || a.status == 'DECLINED' || a.status == 'CANCELLED' || a.status == 'OFFERED') return false;
    return true;
  }).length;
  int get resolvedIncidentsCount => operationalIncidents.where((i) => i.status.toUpperCase() == 'RESOLVED' || i.status.toUpperCase() == 'CLOSED').length;

  int get allIncidentsCount => _incidents.length + _locallyQueuedIncidents.length;
  int get testDemoCount => testDemoIncidents.length;

  // ==================== FILTER SETTERS & DISMISSALS ====================
  void dismissNewIncidentBanner() {
    _newlyArrivedIncident = null;
    notifyListeners();
  }

  void setStatusFilter(String filter) {
    _statusFilter = filter;
    notifyListeners();
  }

  void setSeverityFilter(String filter) {
    _severityFilter = filter;
    notifyListeners();
  }

  bool _isTestingOverride = false;

  /// Visible for testing to inject mock backend state into dashboard
  @visibleForTesting
  void setOperationalDataForTesting({
    List<IncidentReportModel>? incidents,
    List<AssignmentModel>? assignments,
    List<Map<String, dynamic>>? agencies,
  }) {
    _isTestingOverride = true;
    if (incidents != null) _incidents = incidents;
    if (assignments != null) _assignments = assignments;
    if (agencies != null) _agencies = agencies;
    _isLoadingIncidents = false;
    _isLoadingAssignments = false;
    _isLoadingAgencies = false;
    _incidentError = null;
    notifyListeners();
  }

  // ==================== REALTIME WEBSOCKET SYNC ====================
  void _initRealtimeListeners() {
    try {
      final realtime = RealtimeService();
      realtime.connect();

      _incidentWsSub = realtime.incidentEvents.listen((eventData) {
        debugPrint('📡 Realtime incident event in DashboardProvider');
        final incData = eventData['incident'] as Map<String, dynamic>?;
        if (incData != null) {
          final updatedModel = IncidentReportModel.fromMap(incData);
          final idx = _incidents.indexWhere((i) => i.id == updatedModel.id || i.clientIncidentId == updatedModel.clientIncidentId);
          if (idx != -1) {
            _incidents[idx] = updatedModel;
          } else {
            _incidents.insert(0, updatedModel);
          }
          notifyListeners();
        }
      });

      _assignmentWsSub = realtime.assignmentEvents.listen((eventData) {
        debugPrint('📡 Realtime assignment event in DashboardProvider');
        final assignData = eventData['assignment'] as Map<String, dynamic>?;
        if (assignData != null) {
          final updatedAssignment = AssignmentModel.fromMap(assignData);
          final idx = _assignments.indexWhere((a) => a.id == updatedAssignment.id);
          if (idx != -1) {
            _assignments[idx] = updatedAssignment;
          } else {
            _assignments.insert(0, updatedAssignment);
          }
          notifyListeners();
        }
      });
    } catch (e) {
      debugPrint('⚠️ DashboardProvider realtime listener note: $e');
    }
  }

  // ==================== OPERATIONAL DATA LOADING & POLLING ====================

  /// Start periodic background polling for automatic emergency discovery
  void startPeriodicPolling({Duration interval = const Duration(seconds: 4), String? token}) {
    if (_isTestingOverride) return;
    _activePollingToken = token;
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = Timer.periodic(interval, (_) {
      fetchOperationalData(token: _activePollingToken, isSilent: true);
    });
  }

  /// Stop periodic background polling
  void stopPeriodicPolling() {
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = null;
  }

  bool _isFetchingOperationalData = false;

  /// Whether a backend fetch of operational data is currently in flight
  bool get isFetchingOperationalData => _isFetchingOperationalData;

  /// Fetch full suite of operational data from backend (Incidents, Assignments, Agencies, GIS, Notifications)
  Future<void> fetchOperationalData({String? token, bool isSilent = false}) async {
    if (_isTestingOverride) {
      _isLoadingIncidents = false;
      _isLoadingAssignments = false;
      _isLoadingAgencies = false;
      notifyListeners();
      return;
    }

    // Guard against overlapping concurrent requests
    if (_isFetchingOperationalData) {
      debugPrint('⏭️ DashboardProvider: fetch already in flight, skipping overlapping poll');
      return;
    }
    _isFetchingOperationalData = true;

    if (!isSilent) {
      _isLoadingIncidents = true;
      _isLoadingAssignments = true;
      _isLoadingAgencies = true;
      _incidentError = null;
      notifyListeners();
    }

    final stopwatch = Stopwatch()..start();

    try {
      String? incidentFetchErr;
      String? assignmentsFetchErr;
      String? sihFetchErr;

      final incidentsFuture = ApiService.getIncidentReports(token: token).then<List<IncidentReportModel>>((v) => v).catchError((e) {
        incidentFetchErr = e.toString();
        debugPrint('⚠️ DashboardProvider: getIncidentReports failed: $e');
        return _incidents;
      });

      final assignmentsFuture = ApiService.getAssignments(token: token).then<List<AssignmentModel>>((v) => v).catchError((e) {
        assignmentsFetchErr = e.toString();
        debugPrint('⚠️ DashboardProvider: getAssignments failed: $e');
        return _assignments;
      });

      final agenciesFuture = ApiService.getAgencies(token: token).then<List<Map<String, dynamic>>>((v) => v).catchError((e) {
        debugPrint('⚠️ DashboardProvider: getAgencies failed: $e');
        return _agencies;
      });

      final respondersFuture = ApiService.getResponders(token: token).then<List<Map<String, dynamic>>>((v) => v).catchError((e) {
        debugPrint('⚠️ DashboardProvider: getResponders failed: $e');
        return _responders;
      });

      final gisFuture = ApiService.getGisOverview(token: token).then<GisOverviewModel?>((v) => v).catchError((e) {
        sihFetchErr = e.toString();
        debugPrint('⚠️ DashboardProvider: getGisOverview failed: $e');
        return _gisOverview;
      });

      final notifFuture = ApiService.getNotifications(token: token).then<List<Map<String, dynamic>>>((v) => v).catchError((e) {
        debugPrint('⚠️ DashboardProvider: getNotifications failed: $e');
        return _notifications;
      });

      final offlineFuture = LocalStorageService.getPendingOfflineQueueItems(type: 'incident_report').catchError((e) {
        debugPrint('⚠️ DashboardProvider: getPendingOfflineQueueItems failed: $e');
        return <Map<String, dynamic>>[];
      });

      // Parallel requests for optimal operational latency
      final results = await Future.wait([
        incidentsFuture,
        assignmentsFuture,
        agenciesFuture,
        respondersFuture,
        gisFuture,
        notifFuture,
        offlineFuture,
      ]);

      final fetchedIncidents = results[0] as List<IncidentReportModel>;
      final fetchedAssignments = results[1] as List<AssignmentModel>;
      final fetchedAgencies = results[2] as List<Map<String, dynamic>>;
      final fetchedResponders = results[3] as List<Map<String, dynamic>>;
      final fetchedGis = results[4] as GisOverviewModel?;
      final fetchedNotifications = results[5] as List<Map<String, dynamic>>;

      final pendingOffline = results[6] as List<Map<String, dynamic>>;
      final fetchedOfflineQueued = pendingOffline.map((item) {
        final payload = item['payload'] as Map<String, dynamic>? ?? {};
        return IncidentReportModel.fromMap(payload).copyWith(
          dispatchStatus: 'LOCALLY_QUEUED',
          isOfflineQueued: true,
        );
      }).toList();

      // Detect newly arrived incidents for in-app alert banner
      IncidentReportModel? arrived;
      if (_knownIncidentIds.isNotEmpty) {
        for (final inc in fetchedIncidents) {
          if (!_knownIncidentIds.contains(inc.id) && !_knownIncidentIds.contains(inc.clientIncidentId)) {
            arrived = inc;
            break;
          }
        }
      }
      if (arrived != null) {
        _newlyArrivedIncident = arrived;
      }
      _knownIncidentIds.addAll(fetchedIncidents.map((i) => i.id));
      _knownIncidentIds.addAll(fetchedIncidents.where((i) => i.clientIncidentId.isNotEmpty).map((i) => i.clientIncidentId));

      // Change detection: Check if operational content actually changed
      bool hasChanges = false;
      if (_incidents.length != fetchedIncidents.length ||
          _assignments.length != fetchedAssignments.length ||
          _agencies.length != fetchedAgencies.length ||
          _locallyQueuedIncidents.length != fetchedOfflineQueued.length ||
          arrived != null) {
        hasChanges = true;
      } else {
        // Compare items
        for (int i = 0; i < _incidents.length; i++) {
          if (_incidents[i].id != fetchedIncidents[i].id ||
              _incidents[i].status != fetchedIncidents[i].status ||
              _incidents[i].severity != fetchedIncidents[i].severity) {
            hasChanges = true;
            break;
          }
        }
      }

      _incidents = fetchedIncidents;
      _assignments = fetchedAssignments;
      _agencies = fetchedAgencies;
      _responders = fetchedResponders;
      if (fetchedGis != null) {
        _gisOverview = fetchedGis;
      }
      _notifications = fetchedNotifications;
      _locallyQueuedIncidents = fetchedOfflineQueued;

      stopwatch.stop();
      _lastSyncLatencyMs = stopwatch.elapsedMilliseconds;
      _lastDataSync = DateTime.now();
      
      // Never mask a real backend failure with zero/cached state
      if (incidentFetchErr != null) {
        _incidentError = 'Backend unreachable: $incidentFetchErr';
        hasChanges = true;
      } else {
        if (assignmentsFetchErr != null || sihFetchErr != null) {
          debugPrint('⚠️ Auxiliary sync note: assignments=$assignmentsFetchErr, gis=$sihFetchErr');
        }
        _incidentError = null;
      }

      debugPrint('✅ DashboardProvider: synced ${_incidents.length} incidents in ${_lastSyncLatencyMs}ms (changes=$hasChanges, ${fetchedOfflineQueued.length} queued)');

      // If silent poll and no changes occurred, suppress unnecessary full-screen widget rebuilds!
      if (!isSilent || hasChanges) {
        notifyListeners();
      }
    } catch (e) {
      stopwatch.stop();
      _lastSyncLatencyMs = stopwatch.elapsedMilliseconds;
      _incidentError = 'Failed to sync backend operational data: $e';
      debugPrint('❌ DashboardProvider fetch error: $e');
      notifyListeners();
    } finally {
      _isFetchingOperationalData = false;
      _isLoadingIncidents = false;
      _isLoadingAssignments = false;
      _isLoadingAgencies = false;
    }
  }

  /// Fetch incidents only
  Future<void> fetchIncidents({String? token, bool isSilent = false}) async {
    if (!isSilent) {
      _isLoadingIncidents = true;
      _incidentError = null;
      notifyListeners();
    }

    try {
      _incidents = await ApiService.getIncidentReports(token: token);
      _lastDataSync = DateTime.now();
      _incidentError = null;
    } catch (e) {
      _incidentError = 'Failed to load live incidents: $e';
    } finally {
      _isLoadingIncidents = false;
      notifyListeners();
    }
  }

  /// Fetch candidate responder recommendations for an incident
  Future<Map<String, dynamic>?> fetchMatchingRecommendations(String incidentId, {int maxResults = 5, String? token}) async {
    try {
      return await ApiService.getMatchingRecommendations(
        incidentId: incidentId,
        maxResults: maxResults,
        token: token,
      );
    } catch (e) {
      debugPrint('❌ Error getting matching recommendations: $e');
      return null;
    }
  }

  /// Dispatch a recommended responder to an incident (POST /api/assignments with ADMIN role)
  Future<AssignmentModel?> dispatchResponder({
    required String incidentId,
    String? responderId,
    String? agencyId,
    String? volunteerId,
    String assignmentType = 'PROFESSIONAL',
    String? role = 'First Aid & Evacuation Support',
    double? distanceKm,
    double? matchScore,
    String? notes,
    String? token,
  }) async {
    try {
      final assignment = await ApiService.createAssignment(
        incidentId: incidentId,
        responderId: responderId,
        agencyId: agencyId,
        volunteerId: volunteerId,
        assignmentType: assignmentType,
        role: role,
        distanceKm: distanceKm,
        matchScore: matchScore,
        notes: notes,
        token: token,
      );

      if (assignment != null) {
        _assignments = [assignment, ..._assignments];
        // Update local incident status to reflect dispatch
        final idx = _incidents.indexWhere((i) => i.id == incidentId);
        if (idx != -1) {
          _incidents[idx] = _incidents[idx].copyWith(
            status: 'ASSIGNED',
            dispatchStatus: 'ASSIGNMENT_CREATED',
          );
        }
        notifyListeners();
        return assignment;
      }
    } catch (e) {
      debugPrint('❌ Error dispatching responder: $e');
    }
    return null;
  }

  /// Mark an incident resolved from Admin Command Center
  Future<bool> markIncidentResolved(String incidentId, {String? notes, String? token}) async {
    try {
      final updated = await ApiService.updateIncidentReport(
        incidentId,
        status: 'RESOLVED',
        token: token,
      );
      if (updated != null) {
        final idx = _incidents.indexWhere((i) => i.id == incidentId);
        if (idx != -1) {
          _incidents[idx] = updated;
        }
        notifyListeners();
        return true;
      }
    } catch (e) {
      debugPrint('❌ Error marking incident resolved: $e');
    }
    return false;
  }

  /// Update official emergency service unit dispatch status (ACCEPTED, EN_ROUTE, ARRIVED, RESOLVED)
  Future<bool> updateOfficialServiceDispatch({
    required String incidentId,
    required String agencyId,
    required String status,
    String? notes,
    String? token,
  }) async {
    try {
      final assignmentId = 'ASG-AGY-$agencyId-$incidentId';
      final ok = await ApiService.updateAssignmentStatus(
        assignmentId: assignmentId,
        status: status,
        actorUserId: agencyId,
        token: token,
      );
      if (ok) {
        await fetchOperationalData(token: token, isSilent: true);
        return true;
      }
    } catch (e) {
      debugPrint('❌ Error updating agency dispatch: $e');
    }
    return false;
  }

  // ==================== LOCATION & SENSOR METHODS ====================
  Future<void> updateLocation() async {
    _isLocationLoading = true;
    _locationError = null;
    notifyListeners();

    try {
      final location = await LocationService.getCurrentLocation();
      if (location != null) {
        _userLatitude = location.latitude;
        _userLongitude = location.longitude;
        _lastLocationUpdate = DateTime.now();
        debugPrint('📍 Location updated: $_userLatitude, $_userLongitude');
      } else {
        _locationError = 'Could not get location';
      }
    } catch (e) {
      _locationError = 'Location error: $e';
      debugPrint('❌ Location error: $e');
    } finally {
      _isLocationLoading = false;
      notifyListeners();
    }
  }

  void startLocationTracking() {
    LocationService.getLocationStream(updateInterval: const Duration(seconds: 30)).listen((location) {
      _userLatitude = location.latitude;
      _userLongitude = location.longitude;
      _lastLocationUpdate = DateTime.now();
      notifyListeners();
    });
  }

  Future<void> syncLocationToBackend(String userId, String? token) async {
    try {
      await ApiService.updateLocation(
        userId: userId,
        latitude: _userLatitude,
        longitude: _userLongitude,
        token: token,
      );
      debugPrint('✅ Location synced to backend');
    } catch (e) {
      debugPrint('❌ Sync location error: $e');
    }
  }

  void clearError() {
    _incidentError = null;
    _locationError = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _incidentWsSub?.cancel();
    _assignmentWsSub?.cancel();
    _autoRefreshTimer?.cancel();
    super.dispose();
  }
}
