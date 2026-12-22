import 'dart:async';
import 'package:flutter/material.dart';
import '../models/alert_model.dart';
import '../models/assignment_model.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../services/realtime_service.dart';

class ResponderProvider extends ChangeNotifier {
  // Legacy alert fields (preserved for existing compatibility)
  List<AlertModel> _nearbyAlerts = [];
  bool _isLoadingAlerts = false;
  String? _error;
  AlertModel? _acceptedAlert;

  // Phase 2.4 SIH Full Responder Assignment Operations
  List<AssignmentModel> _assignments = [];
  AssignmentModel? _activeAssignment;
  bool _isLoadingAssignments = false;
  String? _assignmentError;
  String _availabilityStatus = 'AVAILABLE'; // AVAILABLE, BUSY, OFF_DUTY
  DateTime? _lastSyncTime;
  bool _isOffline = false;

  Timer? _pollingTimer;
  StreamSubscription? _wsSubscription;
  bool _isTestingOverride = false;

  ResponderProvider() {
    _initRealtime();
  }

  @visibleForTesting
  void setAssignmentsForTesting(List<AssignmentModel> list) {
    _isTestingOverride = true;
    _assignments = list;
    _isLoadingAssignments = false;
    _isOffline = false;
    _assignmentError = null;
    notifyListeners();
  }

  // Getters
  List<AlertModel> get nearbyAlerts => _nearbyAlerts;
  bool get isLoadingAlerts => _isLoadingAlerts;
  String? get error => _error;
  AlertModel? get acceptedAlert => _acceptedAlert;

  List<AssignmentModel> get assignments => _assignments;
  AssignmentModel? get activeAssignment => _activeAssignment;
  bool get isLoadingAssignments => _isLoadingAssignments;
  String? get assignmentError => _assignmentError;
  String get availabilityStatus => _availabilityStatus;
  DateTime? get lastSyncTime => _lastSyncTime;
  bool get isOffline => _isOffline;

  /// Setup WebSocket listener with automatic polling fallback
  void _initRealtime() {
    try {
      final realtime = RealtimeService();
      realtime.connect();

      _wsSubscription = realtime.assignmentEvents.listen((eventData) {
        debugPrint('📡 Realtime assignment event received in ResponderProvider');
        final assignData = eventData['assignment'] as Map<String, dynamic>?;
        if (assignData != null && assignData['id'] != null) {
          final updatedId = assignData['id'].toString();
          final updatedStatus = assignData['status']?.toString();
          if (updatedStatus != null) {
            final idx = _assignments.indexWhere((a) => a.id == updatedId);
            if (idx != -1) {
              _assignments[idx] = _assignments[idx].copyWith(status: updatedStatus);
              if (_activeAssignment?.id == updatedId) {
                _activeAssignment = _assignments[idx];
              }
              notifyListeners();
            }
          }
        }
      });
    } catch (e) {
      debugPrint('⚠️ Realtime init note: $e');
    }
  }

  /// Start periodic background REST polling (every 5s) for live dispatch discovery
  void startPeriodicPolling({String? responderId, String? token, Duration interval = const Duration(seconds: 5)}) {
    if (_isTestingOverride) return;
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(interval, (_) {
      fetchAssignments(responderId: responderId, token: token, isSilent: true);
    });
  }

  void stopPeriodicPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
  }

  // ==================== SIH ASSIGNMENT LIFECYCLE ====================

  /// Fetch all dispatches for this responder
  Future<void> fetchAssignments({
    String? responderId,
    String? token,
    bool isSilent = false,
  }) async {
    if (_isTestingOverride) {
      _isLoadingAssignments = false;
      notifyListeners();
      return;
    }
    if (!isSilent) {
      _isLoadingAssignments = true;
      _assignmentError = null;
      notifyListeners();
    }

    try {
      final results = await ApiService.getAssignments(
        responderId: responderId,
        token: token,
        throwOnError: true,
      );

      _assignments = results;
      _lastSyncTime = DateTime.now();
      _isOffline = false;
      _assignmentError = null;

      // Automatically determine active assignment (in-flight state)
      final inFlight = _assignments.where((a) =>
          a.status == 'ACCEPTED' ||
          a.status == 'EN_ROUTE' ||
          a.status == 'ARRIVED' ||
          a.status == 'RESPONDING').toList();

      if (inFlight.isNotEmpty) {
        _activeAssignment = inFlight.first;
        _availabilityStatus = 'BUSY';
      } else if (_activeAssignment != null && _activeAssignment!.isResolved) {
        _activeAssignment = null;
        _availabilityStatus = 'AVAILABLE';
      }

      debugPrint('✅ Fetched ${_assignments.length} responder assignments');
    } catch (e) {
      _isOffline = true;
      _assignmentError = 'Could not sync assignments from server';
      debugPrint('⚠️ Fetch assignments error: $e');
    } finally {
      if (!isSilent) {
        _isLoadingAssignments = false;
        notifyListeners();
      }
    }
  }

  /// Transition lifecycle: ACCEPT dispatch
  Future<bool> acceptAssignment(
    AssignmentModel assignment, {
    String? actorUserId,
    String? token,
  }) async {
    return _transitionLifecycle(
      assignment: assignment,
      targetStatus: 'ACCEPTED',
      actorUserId: actorUserId,
      token: token,
      onSuccess: () {
        _availabilityStatus = 'BUSY';
      },
    );
  }

  /// Transition lifecycle: DECLINE dispatch
  Future<bool> declineAssignment(
    AssignmentModel assignment, {
    required String reason,
    String? actorUserId,
    String? token,
  }) async {
    return _transitionLifecycle(
      assignment: assignment,
      targetStatus: 'DECLINED',
      declineReason: reason,
      actorUserId: actorUserId,
      token: token,
      onSuccess: () {
        if (_activeAssignment?.id == assignment.id) {
          _activeAssignment = null;
          _availabilityStatus = 'AVAILABLE';
        }
      },
    );
  }

  /// Transition lifecycle: EN_ROUTE
  Future<bool> startEnRoute(
    AssignmentModel assignment, {
    String? actorUserId,
    String? token,
  }) async {
    return _transitionLifecycle(
      assignment: assignment,
      targetStatus: 'EN_ROUTE',
      actorUserId: actorUserId,
      token: token,
      onSuccess: () {
        _availabilityStatus = 'BUSY';
      },
    );
  }

  /// Transition lifecycle: ARRIVED ON SCENE
  Future<bool> markArrived(
    AssignmentModel assignment, {
    String? actorUserId,
    String? token,
  }) async {
    return _transitionLifecycle(
      assignment: assignment,
      targetStatus: 'ARRIVED',
      actorUserId: actorUserId,
      token: token,
    );
  }

  /// Transition lifecycle: RESPONDING
  Future<bool> startResponding(
    AssignmentModel assignment, {
    String? actorUserId,
    String? token,
  }) async {
    return _transitionLifecycle(
      assignment: assignment,
      targetStatus: 'RESPONDING',
      actorUserId: actorUserId,
      token: token,
    );
  }

  /// Transition lifecycle: RESOLVED
  Future<bool> resolveAssignment(
    AssignmentModel assignment, {
    String? outcomeNotes,
    String? actorUserId,
    String? token,
  }) async {
    return _transitionLifecycle(
      assignment: assignment,
      targetStatus: 'RESOLVED',
      actorUserId: actorUserId,
      token: token,
      onSuccess: () {
        if (_activeAssignment?.id == assignment.id) {
          _activeAssignment = null;
          _availabilityStatus = 'AVAILABLE';
        }
      },
    );
  }

  /// Authoritative Lifecycle Transition Worker
  Future<bool> _transitionLifecycle({
    required AssignmentModel assignment,
    required String targetStatus,
    String? declineReason,
    String? actorUserId,
    String? token,
    VoidCallback? onSuccess,
  }) async {
    // 1. Strict client-side validation against authoritative SIH state machine
    if (!assignment.canTransitionTo(targetStatus)) {
      _assignmentError = 'Cannot transition assignment from ${assignment.status} to $targetStatus.';
      debugPrint('⛔ Invalid state transition blocked: ${assignment.status} -> $targetStatus');
      notifyListeners();
      return false;
    }

    _assignmentError = null;

    try {
      final success = await ApiService.updateAssignmentStatus(
        assignmentId: assignment.id,
        status: targetStatus,
        declineReason: declineReason,
        actorUserId: actorUserId,
        token: token,
      );

      if (success) {
        final updated = assignment.copyWith(
          status: targetStatus,
          declineReason: declineReason ?? assignment.declineReason,
          acceptedAt: targetStatus == 'ACCEPTED' ? DateTime.now() : assignment.acceptedAt,
          declinedAt: targetStatus == 'DECLINED' ? DateTime.now() : assignment.declinedAt,
          enRouteAt: targetStatus == 'EN_ROUTE' ? DateTime.now() : assignment.enRouteAt,
          arrivedAt: targetStatus == 'ARRIVED' ? DateTime.now() : assignment.arrivedAt,
          respondingAt: targetStatus == 'RESPONDING' ? DateTime.now() : assignment.respondingAt,
          completedAt: targetStatus == 'RESOLVED' ? DateTime.now() : assignment.completedAt,
        );

        final idx = _assignments.indexWhere((a) => a.id == assignment.id);
        if (idx != -1) {
          _assignments[idx] = updated;
        }

        if (targetStatus == 'ACCEPTED' || targetStatus == 'EN_ROUTE' || targetStatus == 'ARRIVED' || targetStatus == 'RESPONDING') {
          _activeAssignment = updated;
        } else if (targetStatus == 'RESOLVED' || targetStatus == 'DECLINED') {
          if (_activeAssignment?.id == assignment.id) {
            _activeAssignment = null;
          }
        }

        onSuccess?.call();
        notifyListeners();
        return true;
      } else {
        _assignmentError = 'Server rejected status update to $targetStatus';
        notifyListeners();
        return false;
      }
    } catch (e) {
      _assignmentError = 'Failed to update assignment status: $e';
      debugPrint('❌ Update status error: $e');
      notifyListeners();
      return false;
    }
  }

  /// Update responder availability status (AVAILABLE, BUSY, OFF_DUTY)
  Future<bool> updateAvailability({
    required String responderId,
    required String status,
    String? token,
  }) async {
    try {
      final success = await ApiService.updateResponderAvailability(
        responderId: responderId,
        availabilityStatus: status,
        token: token,
      );
      if (success) {
        _availabilityStatus = status;
        notifyListeners();
        return true;
      }
    } catch (e) {
      _assignmentError = 'Failed to update availability';
      debugPrint('⚠️ Update availability error: $e');
    }
    return false;
  }

  /// Broadcast live tactical GPS telemetry coordinates
  Future<bool> broadcastLocation({
    required String responderId,
    required double latitude,
    required double longitude,
    String? token,
  }) async {
    try {
      return await ApiService.updateResponderLocation(
        responderId: responderId,
        latitude: latitude,
        longitude: longitude,
        accuracyMeters: 5.0,
        source: 'GPS',
        token: token,
      );
    } catch (e) {
      debugPrint('⚠️ Broadcast location error: $e');
      return false;
    }
  }

  /// Request matching candidate recommendations for an incident
  Future<List<Map<String, dynamic>>> requestMatchingRecommendations(
    String incidentId, {
    int maxResults = 5,
    String? token,
  }) async {
    try {
      final res = await ApiService.getMatchingRecommendations(
        incidentId: incidentId,
        maxResults: maxResults,
        token: token,
      );
      if (res != null && res['recommendations'] is List) {
        return List<Map<String, dynamic>>.from(res['recommendations']);
      }
    } catch (e) {
      debugPrint('⚠️ ResponderProvider matching request error: $e');
    }
    return [];
  }

  /// Create and dispatch assignment to eligible responder
  Future<AssignmentModel?> dispatchResponderToIncident({
    required String incidentId,
    required String responderId,
    String? agencyId,
    String? volunteerId,
    String assignmentType = 'PROFESSIONAL',
    String? role,
    double? distanceKm,
    double? matchScore,
    String? notes,
    String? token,
  }) async {
    try {
      final assignment = await ApiService.createAssignment(
        incidentId: incidentId,
        agencyId: agencyId,
        responderId: responderId,
        volunteerId: volunteerId,
        assignmentType: assignmentType,
        role: role,
        distanceKm: distanceKm,
        matchScore: matchScore,
        notes: notes,
        token: token,
      );

      if (assignment != null) {
        _assignments.insert(0, assignment);
        _activeAssignment = assignment;
        notifyListeners();

        // Record dispatch notification
        await ApiService.createNotification(
          incidentId: incidentId,
          assignmentId: assignment.id,
          recipientUserId: responderId,
          agencyId: agencyId,
          notificationType: 'INCIDENT_ASSIGNED',
          title: 'Emergency Incident Assigned',
          message: 'You have been dispatched to incident ${assignment.incidentPublicId ?? incidentId}',
          token: token,
        );

        return assignment;
      }
    } catch (e) {
      debugPrint('⚠️ ResponderProvider dispatch error: $e');
    }
    return null;
  }

  // ==================== LEGACY COMPATIBILITY METHODS ====================

  /// Fetch nearby alerts for responder (preserved for backward compatibility)
  Future<void> fetchNearbyAlerts({
    required double latitude,
    required double longitude,
    double radiusKm = 10,
    String? token,
  }) async {
    _isLoadingAlerts = true;
    _error = null;
    notifyListeners();

    try {
      _nearbyAlerts = await ApiService.getNearbyAlerts(
        latitude: latitude,
        longitude: longitude,
        radiusKm: radiusKm,
        token: token,
      );
      
      _nearbyAlerts.sort((a, b) {
        final distA = LocationService.calculateDistance(
          lat1: latitude,
          lng1: longitude,
          lat2: a.latitude,
          lng2: a.longitude,
        );
        final distB = LocationService.calculateDistance(
          lat1: latitude,
          lng1: longitude,
          lat2: b.latitude,
          lng2: b.longitude,
        );
        return distA.compareTo(distB);
      });

      debugPrint('✅ Fetched ${_nearbyAlerts.length} nearby alerts');
    } catch (e) {
      _error = 'Failed to fetch alerts: $e';
      debugPrint('❌ Fetch nearby alerts error: $e');
    } finally {
      _isLoadingAlerts = false;
      notifyListeners();
    }
  }

  /// Accept an alert as responder (preserved for backward compatibility)
  Future<bool> acceptAlert({
    required AlertModel alert,
    required String responderId,
    String? token,
  }) async {
    try {
      final success = await ApiService.acceptAlert(
        alertId: alert.id,
        responderId: responderId,
        token: token,
      );

      if (success) {
        _acceptedAlert = alert.copyWith(
          responderId: responderId,
          status: 'accepted',
        );
        _nearbyAlerts.removeWhere((a) => a.id == alert.id);
        notifyListeners();
        return true;
      }
      return false;
    } catch (e) {
      _error = 'Failed to accept alert: $e';
      return false;
    } finally {
      notifyListeners();
    }
  }

  /// Reject/decline an alert (preserved for backward compatibility)
  Future<bool> declineAlert({
    required AlertModel alert,
    String? token,
  }) async {
    try {
      _nearbyAlerts.removeWhere((a) => a.id == alert.id);
      notifyListeners();
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Calculate distance to alert (preserved for backward compatibility)
  double getDistanceToAlert(double userLat, double userLng, AlertModel alert) {
    return LocationService.calculateDistance(
      lat1: userLat,
      lng1: userLng,
      lat2: alert.latitude,
      lng2: alert.longitude,
    );
  }

  void clearErrors() {
    _error = null;
    _assignmentError = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _wsSubscription?.cancel();
    super.dispose();
  }
}
