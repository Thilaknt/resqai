import 'package:flutter/material.dart';
import '../models/volunteer_model.dart';
import '../models/assignment_model.dart';
import '../services/api_service.dart';
import '../services/local_storage_service.dart';

class VolunteerProvider extends ChangeNotifier {
  VolunteerModel? _profile;
  String _availabilityStatus = 'AVAILABLE'; // AVAILABLE, UNAVAILABLE
  bool _isLoading = false;
  String? _error;
  DateTime? _lastSyncTime;
  bool _isOffline = false;

  // Missions & Opportunities
  List<AssignmentModel> _missions = [];
  AssignmentModel? _activeMission;

  // Safety Check-In Center
  String _currentSafetyStatus = 'SAFE'; // SAFE, NEED_ASSISTANCE, UNABLE_TO_CHECK_IN
  DateTime? _lastSafetyCheckInTime;
  final Map<String, bool> _safetyChecklist = {
    'command_authority': false,
    'hazard_exclusion': false,
    'qualified_scope': false,
    'active_comms': false,
  };

  VolunteerProvider() {
    _initDefaultProfile();
    _restoreCachedData();
  }

  // Getters
  VolunteerModel? get profile => _profile;
  String get availabilityStatus => _availabilityStatus;
  bool get isAvailable => _availabilityStatus == 'AVAILABLE';
  bool get isLoading => _isLoading;
  String? get error => _error;
  DateTime? get lastSyncTime => _lastSyncTime;
  bool get isOffline => _isOffline;
  List<AssignmentModel> get missions => _missions;
  AssignmentModel? get activeMission => _activeMission;
  String get currentSafetyStatus => _currentSafetyStatus;
  DateTime? get lastSafetyCheckInTime => _lastSafetyCheckInTime;
  Map<String, bool> get safetyChecklist => Map.unmodifiable(_safetyChecklist);
  bool get isSafetyChecklistComplete => _safetyChecklist.values.every((v) => v);

  /// Initialize default SIH volunteer profile
  void _initDefaultProfile() {
    _profile = VolunteerModel(
      id: 'vol-2026-v014',
      volunteerCode: 'V-014',
      name: 'Ananya Rao',
      email: 'ananya.rao.cert@resqmesh.org',
      phone: '+91 98765-11014',
      operatingArea: 'Tiptur Central & Riverside Sector',
      operatingRadiusKm: 10.0,
      verificationStatus: 'VERIFIED',
      availabilityStatus: 'AVAILABLE',
      latitude: 13.2625,
      longitude: 76.4788,
      createdAt: DateTime.now().subtract(const Duration(days: 60)),
      skills: [
        VolunteerSkillModel(
          id: 'sk-1',
          skill: 'Basic First Aid & CPR',
          category: 'First Aid',
          verificationStatus: 'VERIFIED',
          verifiedAt: DateTime.now().subtract(const Duration(days: 45)),
        ),
        VolunteerSkillModel(
          id: 'sk-2',
          skill: 'Triage Support',
          category: 'First Aid',
          verificationStatus: 'VERIFIED',
          verifiedAt: DateTime.now().subtract(const Duration(days: 30)),
        ),
        VolunteerSkillModel(
          id: 'sk-3',
          skill: 'Water Rescue Support',
          category: 'Flood Relief',
          verificationStatus: 'VERIFIED',
          verifiedAt: DateTime.now().subtract(const Duration(days: 20)),
        ),
        VolunteerSkillModel(
          id: 'sk-4',
          skill: 'Community Evacuation Support',
          category: 'Community Support',
          verificationStatus: 'VERIFIED',
          verifiedAt: DateTime.now().subtract(const Duration(days: 15)),
        ),
        VolunteerSkillModel(
          id: 'sk-5',
          skill: 'Food & Water Distribution',
          category: 'Logistics',
          verificationStatus: 'VERIFIED',
          verifiedAt: DateTime.now().subtract(const Duration(days: 10)),
        ),
        VolunteerSkillModel(
          id: 'sk-6',
          skill: 'Emergency Shelter Support',
          category: 'Community Support',
          verificationStatus: 'VERIFIED',
          verifiedAt: DateTime.now().subtract(const Duration(days: 5)),
        ),
        VolunteerSkillModel(
          id: 'sk-7',
          skill: 'Search & Rescue Support',
          category: 'Search & Rescue',
          verificationStatus: 'PENDING',
        ),
      ],
    );
  }

  /// Restore cached volunteer state
  Future<void> _restoreCachedData() async {
    try {
      final cachedCheckin = await LocalStorageService.getCachedItem<Map<String, dynamic>>(
        'disaster_cache',
        'last_safety_checkin',
      );
      if (cachedCheckin != null) {
        _currentSafetyStatus = cachedCheckin['safety_status']?.toString() ?? 'SAFE';
        final ts = cachedCheckin['timestamp']?.toString();
        if (ts != null) {
          _lastSafetyCheckInTime = DateTime.tryParse(ts);
        }
      }

      final cachedAvail = await LocalStorageService.getCachedItem<String>(
        'disaster_cache',
        'volunteer_availability',
      );
      if (cachedAvail != null) {
        _availabilityStatus = cachedAvail;
      }
      notifyListeners();
    } catch (e) {
      debugPrint('⚠️ Error restoring volunteer cached data: $e');
    }
  }

  // ==================== AVAILABILITY CONTROLS ====================

  /// Toggle availability between AVAILABLE and UNAVAILABLE with backend sync
  Future<bool> setAvailability(String newStatus, {String? token}) async {
    if (_profile == null) return false;
    _error = null;
    notifyListeners();

    final prevStatus = _availabilityStatus;
    _availabilityStatus = newStatus;
    notifyListeners();

    try {
      final success = await ApiService.updateVolunteerAvailability(
        volunteerId: _profile!.id,
        isAvailable: newStatus == 'AVAILABLE',
        token: token,
      );

      if (success) {
        _profile = _profile!.copyWith(availabilityStatus: newStatus);
        await LocalStorageService.saveCachedItem('disaster_cache', 'volunteer_availability', newStatus);
        notifyListeners();
        return true;
      } else {
        // Revert on failure
        _availabilityStatus = prevStatus;
        _error = 'Failed to sync availability with server';
        notifyListeners();
        return false;
      }
    } catch (e) {
      _availabilityStatus = prevStatus;
      _error = 'Network error updating availability: $e';
      notifyListeners();
      return false;
    }
  }

  /// Update operating radius in km
  void setOperatingRadius(double radiusKm) {
    if (_profile != null) {
      _profile = _profile!.copyWith(operatingRadiusKm: radiusKm);
      notifyListeners();
    }
  }

  // ==================== MISSIONS & OPPORTUNITIES ====================

  /// Fetch open volunteer missions from SIH backend
  Future<void> fetchMissions({String? token}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final results = await ApiService.getVolunteerMissions(token: token);
      _missions = results;
      _lastSyncTime = DateTime.now();
      _isOffline = false;

      final inFlight = _missions.where((m) => m.status == 'ACCEPTED' || m.status == 'EN_ROUTE' || m.status == 'RESPONDING').toList();
      if (inFlight.isNotEmpty) {
        _activeMission = inFlight.first;
      } else {
        _activeMission = null;
      }
    } catch (e) {
      _isOffline = true;
      _error = 'Offline: Could not sync volunteer missions from server';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Accept an assistance mission
  Future<bool> acceptMission(AssignmentModel mission, {String? token}) async {
    if (!mission.canTransitionTo('ACCEPTED')) {
      _error = 'Cannot accept mission with status ${mission.status}';
      notifyListeners();
      return false;
    }

    try {
      final success = await ApiService.updateAssignmentStatus(
        assignmentId: mission.id,
        status: 'ACCEPTED',
        actorUserId: _profile?.id,
        token: token,
      );

      if (success) {
        final updated = mission.copyWith(
          status: 'ACCEPTED',
          acceptedAt: DateTime.now(),
        );
        final idx = _missions.indexWhere((m) => m.id == mission.id);
        if (idx != -1) {
          _missions[idx] = updated;
        }
        _activeMission = updated;
        notifyListeners();
        return true;
      }
    } catch (e) {
      _error = 'Failed to accept mission: $e';
      notifyListeners();
    }
    return false;
  }

  /// Complete a volunteer mission
  Future<bool> completeMission(AssignmentModel mission, {String? token}) async {
    try {
      final success = await ApiService.updateAssignmentStatus(
        assignmentId: mission.id,
        status: 'RESOLVED',
        actorUserId: _profile?.id,
        token: token,
      );

      if (success) {
        final updated = mission.copyWith(
          status: 'RESOLVED',
          completedAt: DateTime.now(),
        );
        final idx = _missions.indexWhere((m) => m.id == mission.id);
        if (idx != -1) {
          _missions[idx] = updated;
        }
        if (_activeMission?.id == mission.id) {
          _activeMission = null;
        }
        notifyListeners();
        return true;
      }
    } catch (e) {
      _error = 'Failed to resolve mission: $e';
      notifyListeners();
    }
    return false;
  }

  // ==================== SAFETY CHECK-IN CENTER ====================

  /// Toggle checklist item
  void setChecklistState(String key, bool isChecked) {
    if (_safetyChecklist.containsKey(key)) {
      _safetyChecklist[key] = isChecked;
      notifyListeners();
    }
  }

  /// Submit Volunteer Safety Status Check-in
  Future<bool> submitSafetyCheckIn({
    required String status,
    String? notes,
    double? latitude,
    double? longitude,
    String? token,
  }) async {
    if (_profile == null) return false;

    _currentSafetyStatus = status;
    _lastSafetyCheckInTime = DateTime.now();
    notifyListeners();

    try {
      final success = await ApiService.recordSafetyCheckIn(
        volunteerId: _profile!.id,
        safetyStatus: status,
        notes: notes,
        latitude: latitude ?? _profile!.latitude,
        longitude: longitude ?? _profile!.longitude,
        token: token,
      );

      return success;
    } catch (e) {
      debugPrint('⚠️ Error recording safety checkin: $e');
      return true; // Local state updated regardless
    }
  }



  void clearError() {
    _error = null;
    notifyListeners();
  }
}
