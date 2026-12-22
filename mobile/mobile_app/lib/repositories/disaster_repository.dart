import 'package:flutter/foundation.dart';
import '../services/api_service.dart';
import '../services/local_storage_service.dart';
import '../models/shelter_model.dart';
import '../models/weather_model.dart';
import '../models/disaster_alert_model.dart';
import '../models/risk_zone_model.dart';
import '../models/damage_assessment_model.dart';
import '../models/relief_request_model.dart';
import '../models/recovery_task_model.dart';
import '../models/volunteer_model.dart';
import '../models/assignment_model.dart';
import '../models/incident_report_model.dart';

class DisasterRepository {
  const DisasterRepository();

  // ==================== CITIZEN INCIDENT REPORTING & AI TRIAGE ====================

  /// Submit Citizen Emergency Incident Report
  /// Handles write-ahead local persistence, online transmission, offline queuing, and media uploads
  Future<IncidentReportModel> submitIncidentReport(
    IncidentReportModel report, {
    List<String>? mediaFilePaths,
    String? token,
  }) async {
    // 1. Write-Ahead Log: Persist locally on device before attempting transmission
    await LocalStorageService.enqueueOfflineItem(
      type: 'incident_report',
      id: report.clientIncidentId,
      payload: report.toMap(),
      status: 'PENDING',
    );

    IncidentReportModel serverReport;
    try {
      serverReport = await ApiService.submitIncidentReport(report, token: token);
    } on ApiException catch (e) {
      if (e.isPermanent) {
        // Validation / Client error: mark as permanent failure so it is never retried endlessly
        await LocalStorageService.updateOfflineItem(
          id: report.clientIncidentId,
          status: 'FAILED',
          error: e.message,
          isPermanentFailure: true,
        );
      }
      rethrow;
    } catch (e) {
      debugPrint('⚠️ Network failure during submission, maintaining offline queue: $e');
      serverReport = report.copyWith(
        isOfflineQueued: true,
        publicIncidentId: IncidentReportModel.formatOfflinePublicId(report.clientIncidentId),
        status: 'AWAITING_SYNC',
      );
    }

    // If online succeeded, mark as SYNCED in write-ahead log, dequeue from active queue and upload media
    if (!serverReport.isOfflineQueued) {
      await LocalStorageService.markOfflineItemSynced(report.clientIncidentId, serverId: serverReport.id);
      await LocalStorageService.dequeueOfflineItem(report.clientIncidentId);
      if (mediaFilePaths != null && mediaFilePaths.isNotEmpty) {
        for (final path in mediaFilePaths) {
          await ApiService.uploadIncidentMedia(
            incidentId: serverReport.id,
            filePath: path,
            token: token,
          );
        }
      }
    } else if (mediaFilePaths != null && mediaFilePaths.isNotEmpty) {
      // Queue offline media items linked to this client_incident_id
      for (final path in mediaFilePaths) {
        await LocalStorageService.enqueueOfflineItem(
          type: 'media_attachment',
          id: '${report.clientIncidentId}_${DateTime.now().millisecondsSinceEpoch}_${path.hashCode}',
          payload: {
            'incident_id': report.clientIncidentId,
            'file_path': path,
          },
        );
      }
    }

    return serverReport;
  }

  /// Update existing incident details without creating duplicate incidents (Requirement 3C)
  Future<IncidentReportModel?> updateIncidentDetails(
    String incidentId, {
    String? description,
    String? severity,
    String? status,
    int? injuriesCount,
    int? trappedPeopleCount,
    int? estimatedPeopleAffected,
    List<String>? hazards,
    String? additionalNotes,
    String? token,
  }) async {
    final List<String> detailsParts = [];
    if (description != null && description.isNotEmpty) detailsParts.add(description);
    if (injuriesCount != null && injuriesCount > 0) detailsParts.add('Injuries reported: $injuriesCount');
    if (trappedPeopleCount != null && trappedPeopleCount > 0) detailsParts.add('Trapped people: $trappedPeopleCount');
    if (estimatedPeopleAffected != null && estimatedPeopleAffected > 0) detailsParts.add('Estimated affected: $estimatedPeopleAffected');
    if (hazards != null && hazards.isNotEmpty) detailsParts.add('Hazards observed: ${hazards.join(", ")}');
    if (additionalNotes != null && additionalNotes.isNotEmpty) detailsParts.add('Notes: $additionalNotes');

    final updatedDesc = detailsParts.join(' | ');

    return await ApiService.updateIncidentReport(
      incidentId,
      description: updatedDesc.isNotEmpty ? updatedDesc : description,
      severity: severity,
      status: status,
      token: token,
    );
  }

  /// Upload photo/video evidence attachment
  Future<IncidentMediaItem?> uploadIncidentMedia({
    required String incidentId,
    required String filePath,
    String? token,
  }) async {
    return await ApiService.uploadIncidentMedia(
      incidentId: incidentId,
      filePath: filePath,
      token: token,
    );
  }

  /// Retrieve status and details of an incident report
  Future<IncidentReportModel?> getIncidentReport(
    String incidentId, {
    String? token,
  }) async {
    return await ApiService.getIncidentReport(incidentId, token: token);
  }

  /// Perform AI text situational triage (with fallback)
  Future<IncidentAiAnalysisData?> analyzeIncidentText(
    String text, {
    String? token,
  }) async {
    return await ApiService.analyzeIncidentText(text, token: token);
  }

  // ==================== BEFORE DISASTER INTELLIGENCE ====================

  /// Fetch Shelters (network with automatic cache fallback)
  Future<List<ShelterModel>> getShelters({String? token}) async {
    return await ApiService.getShelters(token: token);
  }

  /// Fetch Weather Telemetry
  Future<WeatherModel?> getWeather({
    required double latitude,
    required double longitude,
    String? token,
  }) async {
    return await ApiService.getWeather(
      latitude: latitude,
      longitude: longitude,
      token: token,
    );
  }

  /// Fetch Official Alerts & SACHET / CAP alerts
  Future<List<DisasterAlertModel>> getDisasterAlerts({String? token}) async {
    return await ApiService.getDisasterAlerts(token: token);
  }

  /// Fetch Spatial Risk Zones
  Future<List<RiskZoneModel>> getRiskZones({String? token}) async {
    return await ApiService.getRiskZones(token: token);
  }

  /// Perform spatial risk check against backend
  Future<List<RiskZoneModel>> checkSpatialRisk({
    required double latitude,
    required double longitude,
    String? token,
  }) async {
    return await ApiService.checkSpatialRisk(
      latitude: latitude,
      longitude: longitude,
      token: token,
    );
  }

  // ==================== AFTER DISASTER RECOVERY & RELIEF ====================

  /// Fetch Damage Assessments
  Future<List<DamageAssessmentModel>> getDamageAssessments({String? token}) async {
    return await ApiService.getDamageAssessments(token: token);
  }

  /// Submit Damage Assessment (enqueues if offline)
  Future<bool> submitDamageAssessment(
    DamageAssessmentModel assessment, {
    String? token,
  }) async {
    return await ApiService.submitDamageAssessment(assessment, token: token);
  }

  /// Fetch Relief Requests
  Future<List<ReliefRequestModel>> getReliefRequests({String? token}) async {
    return await ApiService.getReliefRequests(token: token);
  }

  /// Submit Relief Request (enqueues if offline)
  Future<bool> submitReliefRequest(
    ReliefRequestModel request, {
    String? token,
  }) async {
    return await ApiService.submitReliefRequest(request, token: token);
  }

  /// Fetch Recovery Tasks
  Future<List<RecoveryTaskModel>> getRecoveryTasks({String? token}) async {
    return await ApiService.getRecoveryTasks(token: token);
  }

  /// Update Task Progress
  Future<bool> updateRecoveryTaskProgress({
    required String taskId,
    required int progressPercent,
    String? token,
  }) async {
    return await ApiService.updateRecoveryTaskProgress(
      taskId: taskId,
      progressPercent: progressPercent,
      token: token,
    );
  }

  // ==================== VOLUNTEERS ====================

  /// Fetch Volunteers
  Future<List<VolunteerModel>> getVolunteers({String? token}) async {
    return await ApiService.getVolunteers(token: token);
  }

  /// Update Availability
  Future<bool> updateVolunteerAvailability({
    required String volunteerId,
    required bool isAvailable,
    String? token,
  }) async {
    return await ApiService.updateVolunteerAvailability(
      volunteerId: volunteerId,
      isAvailable: isAvailable,
      token: token,
    );
  }

  // ==================== RESPONDER & VOLUNTEER ASSIGNMENT DISPATCH ====================

  /// Fetch Dispatched Assignments
  Future<List<AssignmentModel>> getAssignments({
    String? responderId,
    String? agencyId,
    String? incidentId,
    String? assignmentType,
    String? token,
  }) async {
    return await ApiService.getAssignments(
      responderId: responderId,
      agencyId: agencyId,
      incidentId: incidentId,
      assignmentType: assignmentType,
      token: token,
    );
  }

  /// Get single Assignment by ID
  Future<AssignmentModel?> getAssignmentById(String assignmentId, {String? token}) async {
    return await ApiService.getAssignmentById(assignmentId, token: token);
  }

  /// Update Assignment Status Lifecycle
  Future<bool> updateAssignmentStatus({
    required String assignmentId,
    required String status,
    String? declineReason,
    String? actorUserId,
    String? token,
  }) async {
    return await ApiService.updateAssignmentStatus(
      assignmentId: assignmentId,
      status: status,
      declineReason: declineReason,
      actorUserId: actorUserId,
      token: token,
    );
  }

  /// Update Responder Tactical Location
  Future<bool> updateResponderLocation({
    required String responderId,
    required double latitude,
    required double longitude,
    double accuracyMeters = 5.0,
    String source = 'GPS',
    String? token,
  }) async {
    return await ApiService.updateResponderLocation(
      responderId: responderId,
      latitude: latitude,
      longitude: longitude,
      accuracyMeters: accuracyMeters,
      source: source,
      token: token,
    );
  }

  /// Update Responder Availability
  Future<bool> updateResponderAvailability({
    required String responderId,
    required String availabilityStatus,
    String? token,
  }) async {
    return await ApiService.updateResponderAvailability(
      responderId: responderId,
      availabilityStatus: availabilityStatus,
      token: token,
    );
  }

  /// Fetch Volunteer Missions
  Future<List<AssignmentModel>> getVolunteerMissions({String? token}) async {
    return await ApiService.getVolunteerMissions(token: token);
  }

  /// Record Safety Check-in
  Future<bool> recordSafetyCheckIn({
    required String volunteerId,
    required String safetyStatus,
    String? notes,
    double? latitude,
    double? longitude,
    String? token,
  }) async {
    return await ApiService.recordSafetyCheckIn(
      volunteerId: volunteerId,
      safetyStatus: safetyStatus,
      notes: notes,
      latitude: latitude,
      longitude: longitude,
      token: token,
    );
  }

  // ==================== OFFLINE RECONCILIATION WORKER ====================

  static bool _isSyncing = false;

  /// Flush any queued offline items when connectivity is restored.
  /// Protected against concurrent duplicate submissions via `_isSyncing`.
  Future<int> syncOfflineQueue({String? token}) async {
    if (_isSyncing) {
      debugPrint('⏳ Offline sync already in progress, skipping duplicate call.');
      return 0;
    }

    _isSyncing = true;
    int syncedCount = 0;
    try {
      final items = await LocalStorageService.getPendingOfflineQueueItems();
      for (var item in items) {
        final id = item['id']?.toString() ?? '';
        final type = item['type']?.toString();
        final payload = item['payload'] as Map<String, dynamic>?;
        final currentAttempts = (item['attempts'] as num?)?.toInt() ?? 0;

        if (id.isEmpty || payload == null) continue;

        // Transition status to SYNCING
        await LocalStorageService.updateOfflineItem(
          id: id,
          status: 'SYNCING',
          attempts: currentAttempts + 1,
        );

        bool success = false;
        try {
          if (type == 'incident_report') {
            final model = IncidentReportModel.fromMap(payload, id);
            final res = await ApiService.submitIncidentReport(model, token: token);
            success = !res.isOfflineQueued;
            final bool alreadyAttemptedSms = model.smsAttemptedLocally || payload['sms_attempted_locally'] == true;

            if (success) {
              // Automatically distribute notifications upon successful synchronization
              // Requirement 3: Do not automatically send duplicate SMS messages when connectivity returns
              await ApiService.distributeIncidentReport(
                incident: res,
                dispatchPolicy: {'sendSms': !alreadyAttemptedSms},
                token: token,
              );
            } else {
              // Resilient fallback: If SIH FastAPI was unreachable but network is returning,
              // try distributing to the primary Express notification orchestrator!
              final distRes = await ApiService.distributeIncidentReport(
                incident: model,
                dispatchPolicy: {'sendSms': !alreadyAttemptedSms},
                token: token,
              );
              if (distRes != null && (distRes['incidentId'] != null || distRes['id'] != null)) {
                success = true;
              }
            }
          } else if (type == 'media_attachment') {
            final incId = payload['incident_id']?.toString() ?? '';
            final path = payload['file_path']?.toString() ?? '';
            if (incId.isNotEmpty && path.isNotEmpty) {
              final res = await ApiService.uploadIncidentMedia(
                incidentId: incId,
                filePath: path,
                token: token,
              );
              success = res != null;
            }
          } else if (type == 'damage_assessment') {
            final model = DamageAssessmentModel.fromMap(payload, id);
            success = await ApiService.submitDamageAssessment(model, token: token);
          } else if (type == 'relief_request') {
            final model = ReliefRequestModel.fromMap(payload, id);
            success = await ApiService.submitReliefRequest(model, token: token);
          }
        } on ApiException catch (apiErr) {
          if (apiErr.isPermanent) {
            // Stop retry loop permanently for validation errors
            await LocalStorageService.updateOfflineItem(
              id: id,
              status: 'FAILED',
              error: apiErr.message,
              isPermanentFailure: true,
            );
            continue;
          }
        } catch (syncErr) {
          debugPrint('⚠️ Error processing offline queue item $id: $syncErr');
        }

        if (success) {
          await LocalStorageService.markOfflineItemSynced(id);
          await LocalStorageService.dequeueOfflineItem(id);
          syncedCount++;
        } else {
          // Revert to PENDING with recorded attempt
          await LocalStorageService.updateOfflineItem(
            id: id,
            status: 'PENDING',
          );
        }
      }
    } catch (e) {
      debugPrint('⚠️ Error reconciling offline queue: $e');
    } finally {
      _isSyncing = false;
    }
    return syncedCount;
  }
}
