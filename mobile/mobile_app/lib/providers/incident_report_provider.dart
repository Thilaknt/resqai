import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../models/incident_report_model.dart';
import '../repositories/disaster_repository.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../services/map_service.dart';
import '../services/offline_sms_service.dart';
import '../services/local_storage_service.dart';
import '../services/connectivity_decision_engine.dart';

enum IncidentSubmissionState {
  idle,
  transmitting,
  submittedOnline,
  queuedOfflineModemSmsSent,
  queuedOfflineSmsPermissionDenied,
  queuedOfflineCellularUnavailable,
  queuedOfflineGeneric,
  retryableFailure,
  permanentFailure,
}

class IncidentReportProvider extends ChangeNotifier {
  final DisasterRepository _repository;
  final ImagePicker _picker = ImagePicker();
  final stt.SpeechToText _speechToText = stt.SpeechToText();

  IncidentReportProvider({DisasterRepository? repository})
      : _repository = repository ?? const DisasterRepository();

  // Form State
  String _title = '';
  String _description = '';
  String _incidentType = 'FIRE';
  String _severity = 'P2_HIGH';
  bool _isAnonymous = true;

  // Location State
  // Never initialize reports with fabricated coordinates. Values remain unavailable
  // until LocationService returns a real GPS or cached position snapshot.
  double _latitude = 0.0;
  double _longitude = 0.0;
  double _locationAccuracy = 0.0;
  bool _hasLocation = false;
  bool _isLocationStale = false;
  DateTime? _locationAcquiredAt;
  String _locationName = 'Location Unavailable';
  bool _isLocationLoading = false;
  String? _locationError;

  // Voice Dictation State
  bool _isVoiceListening = false;
  bool _isVoiceInitialized = false;
  String? _voiceError;

  // Media Attachments
  final List<String> _mediaFilePaths = [];
  bool _isMediaProcessing = false;

  // AI Situational Triage State
  IncidentAiAnalysisData? _aiTriage;
  bool _isAnalyzingAi = false;

  // Submission Lifecycle
  bool _isSubmitting = false;
  IncidentSubmissionState _submissionState = IncidentSubmissionState.idle;
  String? _errorMessage;
  IncidentReportModel? _submittedReport;

  /// Force reset the submission spinner if an external platform timeout or watchdog triggers
  void forceResetSubmittingState() {
    if (_isSubmitting) {
      _isSubmitting = false;
      _submissionState = IncidentSubmissionState.idle;
      _errorMessage ??= 'Operation timed out. Retaining incident locally.';
      notifyListeners();
    }
  }

  IncidentSubmissionState get submissionState => _submissionState;

  // Getters
  String get title => _title;
  String get description => _description;
  String get incidentType => _incidentType;
  String get severity => _severity;
  bool get isAnonymous => _isAnonymous;

  double get latitude => _latitude;
  double get longitude => _longitude;
  double get locationAccuracy => _locationAccuracy;
  bool get hasLocation => _hasLocation;
  bool get isLocationStale => _isLocationStale;
  DateTime? get locationAcquiredAt => _locationAcquiredAt;
  String get locationName => _locationName;
  bool get isLocationLoading => _isLocationLoading;
  String? get locationError => _locationError;

  bool get isVoiceListening => _isVoiceListening;
  String? get voiceError => _voiceError;

  List<String> get mediaFilePaths => List.unmodifiable(_mediaFilePaths);
  bool get isMediaProcessing => _isMediaProcessing;

  IncidentAiAnalysisData? get aiTriage => _aiTriage;
  bool get isAnalyzingAi => _isAnalyzingAi;

  bool get isSubmitting => _isSubmitting;
  String? get errorMessage => _errorMessage;
  IncidentReportModel? get submittedReport => _submittedReport;

  // Setters
  void setTitle(String value) {
    _title = value;
    notifyListeners();
  }

  void setDescription(String value) {
    _description = value;
    notifyListeners();
  }

  void setIncidentType(String value) {
    _incidentType = value;
    notifyListeners();
  }

  void setSeverity(String value) {
    _severity = value;
    notifyListeners();
  }

  void setIsAnonymous(bool value) {
    _isAnonymous = value;
    notifyListeners();
  }

  /// Voice dictation intake (Requirement 4)
  /// Spoken intake updates description as user-provided content.
  /// Handles permission denial, errors, and silence gracefully without blocking SOS.
  Future<void> toggleVoiceDictation() async {
    _voiceError = null;

    if (!_isVoiceInitialized) {
      try {
        _isVoiceInitialized = await _speechToText.initialize(
          onStatus: (status) {
            if (status == 'notListening' || status == 'done') {
              _isVoiceListening = false;
              notifyListeners();
            } else if (status == 'listening') {
              _isVoiceListening = true;
              notifyListeners();
            }
          },
          onError: (errorNotification) {
            debugPrint('🔊 Voice dictation error: ${errorNotification.errorMsg}');
            _voiceError = errorNotification.errorMsg;
            _isVoiceListening = false;
            notifyListeners();
          },
        );
      } catch (e) {
        _voiceError = 'Speech recognition initialization failed: $e';
        notifyListeners();
        return;
      }
    }

    if (!_isVoiceInitialized) {
      _voiceError = 'Microphone permission denied or speech recognition unavailable.';
      notifyListeners();
      return;
    }

    if (_isVoiceListening) {
      await _speechToText.stop();
      _isVoiceListening = false;
      notifyListeners();
    } else {
      _isVoiceListening = true;
      notifyListeners();
      await _speechToText.listen(
        onResult: (result) {
          if (result.recognizedWords.isNotEmpty) {
            _description = result.recognizedWords;
            notifyListeners();
          }
        },
      );
    }
  }

  /// Automatically fetch GPS location and reverse-geocode address (Requirement 5)
  /// Distinguishes live GPS, stale cached location, and location unavailable without fabricating 0.0, 0.0
  Future<void> fetchCurrentLocation() async {
    _isLocationLoading = true;
    _locationError = null;
    notifyListeners();

    try {
      final loc = await LocationService.getBestAvailableLocation();
      if (loc.isAvailable && loc.latitude != null && loc.longitude != null) {
        _latitude = loc.latitude!;
        _longitude = loc.longitude!;
        _locationAccuracy = loc.accuracy ?? 15.0;
        _isLocationStale = loc.isStale;
        _locationAcquiredAt = loc.timestamp;
        _hasLocation = true;
        
        final address = await MapService.getAddressFromCoordinates(_latitude, _longitude);
        _locationName = address;
      } else {
        _hasLocation = false;
        _isLocationStale = false;
        _locationName = 'Location Unavailable';
        _locationError = 'GPS unavailable or permission denied. Report may proceed without coordinates.';
      }
    } catch (e) {
      _locationError = 'Could not retrieve coordinates: $e';
    } finally {
      _isLocationLoading = false;
      notifyListeners();
    }
  }

  /// Attach photo from camera
  Future<void> capturePhotoFromCamera() async {
    if (_mediaFilePaths.length >= 4) return;
    _isMediaProcessing = true;
    notifyListeners();

    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1920,
        maxHeight: 1080,
        imageQuality: 85,
      );
      if (photo != null) {
        _mediaFilePaths.add(photo.path);
      }
    } catch (e) {
      debugPrint('⚠️ Camera error: $e');
    } finally {
      _isMediaProcessing = false;
      notifyListeners();
    }
  }

  /// Attach image from gallery
  Future<void> pickPhotoFromGallery() async {
    if (_mediaFilePaths.length >= 4) return;
    _isMediaProcessing = true;
    notifyListeners();

    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1080,
        imageQuality: 85,
      );
      if (image != null) {
        _mediaFilePaths.add(image.path);
      }
    } catch (e) {
      debugPrint('⚠️ Gallery image error: $e');
    } finally {
      _isMediaProcessing = false;
      notifyListeners();
    }
  }

  /// Attach video from gallery
  Future<void> pickVideoFromGallery() async {
    if (_mediaFilePaths.length >= 4) return;
    _isMediaProcessing = true;
    notifyListeners();

    try {
      final XFile? video = await _picker.pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(seconds: 30),
      );
      if (video != null) {
        final file = File(video.path);
        final sizeBytes = await file.length();
        if (sizeBytes <= 25 * 1024 * 1024) {
          _mediaFilePaths.add(video.path);
        } else {
          _errorMessage = 'Selected video exceeds 25 MB size limit.';
        }
      }
    } catch (e) {
      debugPrint('⚠️ Gallery video error: $e');
    } finally {
      _isMediaProcessing = false;
      notifyListeners();
    }
  }

  /// Remove attached media item
  void removeMedia(int index) {
    if (index >= 0 && index < _mediaFilePaths.length) {
      _mediaFilePaths.removeAt(index);
      notifyListeners();
    }
  }

  /// Request AI Situational Triage Preview for incident description
  Future<void> requestAiTriagePreview(String text) async {
    if (text.trim().isEmpty) return;
    _isAnalyzingAi = true;
    notifyListeners();

    try {
      final triage = await _repository.analyzeIncidentText(text);
      if (triage != null) {
        _aiTriage = triage;
        if (triage.severity.isNotEmpty) {
          _severity = triage.severity;
        }
      }
    } catch (e) {
      debugPrint('⚠️ AI Triage error: $e');
    } finally {
      _isAnalyzingAi = false;
      notifyListeners();
    }
  }

  /// One-Tap Minimal Critical Incident Reporting (Requirement 3B)
  /// Submits or queues immediately with best available location without requiring description or attachments
  Future<bool> submitCriticalIncident({
    String? userId,
    String? userName,
    String? token,
    String? category,
    Future<bool> Function(String rationale)? onExplainRationale,
  }) async {
    // Prevent repeated submission from single tap (Phase 2 Requirement 4)
    if (_isSubmitting) {
      debugPrint('⚠️ [ResQ ID] Submission already in flight. Suppressing duplicate tap.');
      return false;
    }

    _isSubmitting = true;
    _submissionState = IncidentSubmissionState.transmitting;
    _errorMessage = null;
    notifyListeners();

    try {
      // Ensure best location before submission if currently loading or unacquired
      if (_isLocationLoading || !_hasLocation || (_latitude == 0.0 && _longitude == 0.0)) {
        try {
          final snapshot = await LocationService.getBestAvailableLocation(freshTimeout: const Duration(seconds: 3));
          if (snapshot.isAvailable && snapshot.latitude != null && snapshot.longitude != null && !(snapshot.latitude == 0.0 && snapshot.longitude == 0.0)) {
            _latitude = snapshot.latitude!;
            _longitude = snapshot.longitude!;
            _locationAccuracy = snapshot.accuracy ?? 15.0;
            _isLocationStale = snapshot.isStale;
            _locationAcquiredAt = snapshot.timestamp;
            _hasLocation = true;
            if (_locationName == 'Location Unavailable' || _locationName.isEmpty) {
              _locationName = 'Emergency Sector (${_latitude.toStringAsFixed(4)}, ${_longitude.toStringAsFixed(4)})';
            }
          }
        } catch (_) {}
      }

      final cat = category ?? _incidentType;
      final nonce = (100000 + Random().nextInt(900000)).toString();
      final clientUuid = 'crit_${DateTime.now().millisecondsSinceEpoch}_$nonce';
      final reporter = _isAnonymous ? 'Anonymous Citizen' : (userName ?? 'Citizen');
      final repUserId = _isAnonymous ? null : userId;
      final publicTrackingId = IncidentReportModel.formatOfflinePublicId(clientUuid);

      debugPrint('🚀 [ResQ ID] Initiating critical report: clientIncidentId=$clientUuid, publicTrackingId=$publicTrackingId');

      final report = IncidentReportModel(
        id: '',
        publicIncidentId: publicTrackingId,
        clientIncidentId: clientUuid,
        title: 'CRITICAL EMERGENCY: $cat',
        incidentType: cat,
        description: _description.trim().isNotEmpty
            ? _description.trim()
            : 'CRITICAL EMERGENCY REPORT: Citizen submitted urgent distress intake for $cat.',
        severity: 'P1_CRITICAL',
        source: 'SOS',
        locationName: _hasLocation ? _locationName : 'Location Unavailable',
        latitude: _hasLocation ? _latitude : 0.0,
        longitude: _hasLocation ? _longitude : 0.0,
        locationAccuracy: _locationAccuracy,
        isLocationStale: _isLocationStale,
        hasLocation: _hasLocation,
        locationAcquiredAt: _locationAcquiredAt,
        dispatchStatus: 'LOCALLY_QUEUED',
        reportedByUserId: repUserId,
        reporterName: reporter,
        reportedAt: DateTime.now(),
      );

      final result = await _repository.submitIncidentReport(
        report,
        mediaFilePaths: _mediaFilePaths,
        token: token,
      );

      _submittedReport = result;

      if (!result.isOfflineQueued && (result.id.isNotEmpty || result.clientIncidentId.isNotEmpty)) {
        _submissionState = IncidentSubmissionState.submittedOnline;
        ConnectivityDecisionEngine().updateLifecycleState(CommunicationState.SYNCHRONIZED, reason: 'Submitted and acknowledged by backend.');
        // Primary POST /api/incidents executes orchestrator distribution atomically.
        // Only query/trigger /distribute if notification state is still unset.
        if (result.notificationDeliveryStatus == 'UNKNOWN' || result.notificationDeliveryStatus == 'PENDING') {
          try {
            final distRes = await ApiService.distributeIncidentReport(
              incident: result,
              token: token,
            );
            final hasDistributed = distRes != null &&
                (distRes['success'] == true || distRes['incidentId'] != null);
            _submittedReport = result.copyWith(
              deliveryChannel: 'ONLINE_PUSH_SMS',
              notificationDeliveryStatus: hasDistributed
                  ? 'PROVIDER_ACCEPTED'
                  : 'QUEUED',
            );
          } catch (e) {
            debugPrint('Online distribution warning: $e');
            _submittedReport = result.copyWith(
              deliveryChannel: 'ONLINE_PUSH_SMS',
              notificationDeliveryStatus: 'QUEUED',
            );
          }
        } else {
          _submittedReport = result.copyWith(deliveryChannel: 'ONLINE_PUSH_SMS');
        }
      } else {
        // Phase 5.7 Requirement: Offline cellular SMS fallback with accurate delivery states
        OfflineSmsResult smsRes;
        try {
          smsRes = await OfflineSmsService.dispatchCellularSmsFallback(
            incident: report,
            onExplainRationale: onExplainRationale,
          ).timeout(
            const Duration(seconds: 12),
            onTimeout: () => OfflineSmsResult(
              success: false,
              channel: 'CELLULAR_SMS',
              status: 'MODEM_TIMEOUT',
              payload: '',
              recipientMasked: '',
              clientIncidentId: report.clientIncidentId,
              smsAttemptedLocally: false,
              isDirectModem: false,
              errorMessage: 'Cellular SMS fallback timed out.',
            ),
          );
        } catch (smsErr) {
          debugPrint('⚠️ Offline SMS dispatch exception: $smsErr');
          smsRes = OfflineSmsResult(
            success: false,
            channel: 'CELLULAR_SMS',
            status: 'FAILED',
            payload: '',
            recipientMasked: '',
            clientIncidentId: report.clientIncidentId,
            smsAttemptedLocally: false,
            isDirectModem: false,
            errorMessage: smsErr.toString(),
          );
        }

        if (smsRes.smsAttemptedLocally) {
          _submissionState = IncidentSubmissionState.queuedOfflineModemSmsSent;
          ConnectivityDecisionEngine().updateLifecycleState(
            CommunicationState.LOCAL_PENDING_SYNC,
            reason: 'Incident sent to radio modem via direct cellular SMS; queued locally for online sync.',
          );
          _submittedReport = result.copyWith(
            deliveryChannel: 'CELLULAR_SMS',
            smsAttemptedLocally: true,
            notificationDeliveryStatus: smsRes.status,
          );
          await LocalStorageService.updateOfflineItem(
            id: result.clientIncidentId,
            updatedPayload: _submittedReport!.toMap(),
          );
        } else {
          final isDenied = smsRes.status == 'BLOCKED_PERMISSION' || smsRes.status == 'PERMISSION_DENIED';
          final isNoCell = smsRes.status == 'CELLULAR_UNAVAILABLE';
          _submissionState = isDenied
              ? IncidentSubmissionState.queuedOfflineSmsPermissionDenied
              : (isNoCell
                  ? IncidentSubmissionState.queuedOfflineCellularUnavailable
                  : IncidentSubmissionState.queuedOfflineGeneric);

          ConnectivityDecisionEngine().updateLifecycleState(
            isDenied
                ? CommunicationState.OFFLINE_NO_SMS_PERMISSION
                : (isNoCell ? CommunicationState.OFFLINE_NO_CELLULAR_SERVICE : CommunicationState.LOCAL_PENDING_SYNC),
            reason: smsRes.errorMessage ?? 'Offline queue active',
          );

          _submittedReport = result.copyWith(
            deliveryChannel: 'LOCAL_PENDING_SYNC',
            smsAttemptedLocally: false,
            notificationDeliveryStatus: isDenied
                ? 'BLOCKED_PERMISSION'
                : (smsRes.status == 'CELLULAR_UNAVAILABLE' ? 'CELLULAR_UNAVAILABLE' : 'QUEUED'),
          );
          await LocalStorageService.updateOfflineItem(
            id: result.clientIncidentId,
            updatedPayload: _submittedReport!.toMap(),
            error: smsRes.errorMessage,
          );
        }
      }

      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _submissionState = e.isPermanent
          ? IncidentSubmissionState.permanentFailure
          : IncidentSubmissionState.retryableFailure;
      return false;
    } catch (e) {
      _errorMessage = 'Failed to submit critical incident: $e';
      _submissionState = IncidentSubmissionState.retryableFailure;
      return false;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  /// Standard Submit Incident Report (Works with or without user login)
  Future<bool> submitIncident({
    String? userId,
    String? userName,
    String? token,
    Future<bool> Function(String rationale)? onExplainRationale,
  }) async {
    // Prevent repeated submission from single tap (Phase 2 Requirement 4)
    if (_isSubmitting) {
      debugPrint('⚠️ [ResQ ID] Submission already in flight. Suppressing duplicate tap.');
      return false;
    }

    // If description is empty, provide default emergency description instead of hard block
    final desc = _description.trim().isNotEmpty 
        ? _description.trim() 
        : 'Emergency incident reported by citizen for $_incidentType.';

    _isSubmitting = true;
    _submissionState = IncidentSubmissionState.transmitting;
    _errorMessage = null;
    notifyListeners();

    try {
      // Ensure best location before submission if currently loading or unacquired
      if (_isLocationLoading || !_hasLocation || (_latitude == 0.0 && _longitude == 0.0)) {
        try {
          final snapshot = await LocationService.getBestAvailableLocation(freshTimeout: const Duration(seconds: 3));
          if (snapshot.isAvailable && snapshot.latitude != null && snapshot.longitude != null && !(snapshot.latitude == 0.0 && snapshot.longitude == 0.0)) {
            _latitude = snapshot.latitude!;
            _longitude = snapshot.longitude!;
            _locationAccuracy = snapshot.accuracy ?? 15.0;
            _isLocationStale = snapshot.isStale;
            _locationAcquiredAt = snapshot.timestamp;
            _hasLocation = true;
            if (_locationName == 'Location Unavailable' || _locationName.isEmpty) {
              _locationName = 'Emergency Sector (${_latitude.toStringAsFixed(4)}, ${_longitude.toStringAsFixed(4)})';
            }
          }
        } catch (_) {}
      }

      final nonce = (100000 + Random().nextInt(900000)).toString();
      final clientUuid = 'rep_${DateTime.now().millisecondsSinceEpoch}_$nonce';
      final reporter = _isAnonymous ? 'Anonymous Citizen' : (userName ?? 'Citizen');
      final repUserId = _isAnonymous ? null : userId;
      final publicTrackingId = IncidentReportModel.formatOfflinePublicId(clientUuid);

      debugPrint('🚀 [ResQ ID] Initiating incident report: clientIncidentId=$clientUuid, publicTrackingId=$publicTrackingId');

      final report = IncidentReportModel(
        id: '',
        publicIncidentId: publicTrackingId,
        clientIncidentId: clientUuid,
        title: _title.trim().isNotEmpty ? _title.trim() : 'Emergency: $_incidentType',
        incidentType: _incidentType,
        description: desc,
        severity: _severity,
        source: _mediaFilePaths.isNotEmpty ? 'MEDIA' : 'TEXT',
        locationName: _hasLocation ? _locationName : 'Location Unavailable',
        latitude: _hasLocation ? _latitude : 0.0,
        longitude: _hasLocation ? _longitude : 0.0,
        locationAccuracy: _locationAccuracy,
        isLocationStale: _isLocationStale,
        hasLocation: _hasLocation,
        locationAcquiredAt: _locationAcquiredAt,
        dispatchStatus: 'LOCALLY_QUEUED',
        reportedByUserId: repUserId,
        reporterName: reporter,
        aiAnalysis: _aiTriage,
        aiAnalysisStatus: _aiTriage != null ? 'COMPLETED' : 'PENDING',
        reportedAt: DateTime.now(),
      );

      final result = await _repository.submitIncidentReport(
        report,
        mediaFilePaths: _mediaFilePaths,
        token: token,
      );

      _submittedReport = result;

      if (!result.isOfflineQueued && (result.id.isNotEmpty || result.clientIncidentId.isNotEmpty)) {
        _submissionState = IncidentSubmissionState.submittedOnline;
        ConnectivityDecisionEngine().updateLifecycleState(CommunicationState.SYNCHRONIZED, reason: 'Submitted and acknowledged by backend.');
        // Primary POST /api/incidents executes orchestrator distribution atomically.
        // Only query/trigger /distribute if notification state is still unset.
        if (result.notificationDeliveryStatus == 'UNKNOWN' || result.notificationDeliveryStatus == 'PENDING') {
          try {
            final distRes = await ApiService.distributeIncidentReport(
              incident: result,
              token: token,
            );
            final hasDistributed = distRes != null &&
                (distRes['success'] == true || distRes['incidentId'] != null);
            _submittedReport = result.copyWith(
              deliveryChannel: 'ONLINE_PUSH_SMS',
              notificationDeliveryStatus: hasDistributed
                  ? 'PROVIDER_ACCEPTED'
                  : 'QUEUED',
            );
          } catch (e) {
            debugPrint('Online distribution warning: $e');
            _submittedReport = result.copyWith(
              deliveryChannel: 'ONLINE_PUSH_SMS',
              notificationDeliveryStatus: 'QUEUED',
            );
          }
        } else {
          _submittedReport = result.copyWith(deliveryChannel: 'ONLINE_PUSH_SMS');
        }
      } else {
        // Phase 5.7 Requirement: Offline cellular SMS fallback with accurate delivery states
        OfflineSmsResult smsRes;
        try {
          smsRes = await OfflineSmsService.dispatchCellularSmsFallback(
            incident: report,
            onExplainRationale: onExplainRationale,
          ).timeout(
            const Duration(seconds: 12),
            onTimeout: () => OfflineSmsResult(
              success: false,
              channel: 'CELLULAR_SMS',
              status: 'MODEM_TIMEOUT',
              payload: '',
              recipientMasked: '',
              clientIncidentId: report.clientIncidentId,
              smsAttemptedLocally: false,
              isDirectModem: false,
              errorMessage: 'Cellular SMS fallback timed out.',
            ),
          );
        } catch (smsErr) {
          debugPrint('⚠️ Offline SMS dispatch exception: $smsErr');
          smsRes = OfflineSmsResult(
            success: false,
            channel: 'CELLULAR_SMS',
            status: 'FAILED',
            payload: '',
            recipientMasked: '',
            clientIncidentId: report.clientIncidentId,
            smsAttemptedLocally: false,
            isDirectModem: false,
            errorMessage: smsErr.toString(),
          );
        }

        if (smsRes.smsAttemptedLocally) {
          _submissionState = IncidentSubmissionState.queuedOfflineModemSmsSent;
          ConnectivityDecisionEngine().updateLifecycleState(
            CommunicationState.LOCAL_PENDING_SYNC,
            reason: 'Incident sent to radio modem via direct cellular SMS; queued locally for online sync.',
          );
          _submittedReport = result.copyWith(
            deliveryChannel: 'CELLULAR_SMS',
            smsAttemptedLocally: true,
            notificationDeliveryStatus: smsRes.status,
          );
          await LocalStorageService.updateOfflineItem(
            id: result.clientIncidentId,
            updatedPayload: _submittedReport!.toMap(),
          );
        } else {
          final isDenied = smsRes.status == 'BLOCKED_PERMISSION' || smsRes.status == 'PERMISSION_DENIED';
          final isNoCell = smsRes.status == 'CELLULAR_UNAVAILABLE';
          _submissionState = isDenied
              ? IncidentSubmissionState.queuedOfflineSmsPermissionDenied
              : (isNoCell
                  ? IncidentSubmissionState.queuedOfflineCellularUnavailable
                  : IncidentSubmissionState.queuedOfflineGeneric);

          ConnectivityDecisionEngine().updateLifecycleState(
            isDenied
                ? CommunicationState.OFFLINE_NO_SMS_PERMISSION
                : (isNoCell ? CommunicationState.OFFLINE_NO_CELLULAR_SERVICE : CommunicationState.LOCAL_PENDING_SYNC),
            reason: smsRes.errorMessage ?? 'Offline queue active',
          );

          _submittedReport = result.copyWith(
            deliveryChannel: 'LOCAL_PENDING_SYNC',
            smsAttemptedLocally: false,
            notificationDeliveryStatus: isDenied
                ? 'BLOCKED_PERMISSION'
                : (smsRes.status == 'CELLULAR_UNAVAILABLE' ? 'CELLULAR_UNAVAILABLE' : 'QUEUED'),
          );
          await LocalStorageService.updateOfflineItem(
            id: result.clientIncidentId,
            updatedPayload: _submittedReport!.toMap(),
            error: smsRes.errorMessage,
          );
        }
      }

      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _submissionState = e.isPermanent
          ? IncidentSubmissionState.permanentFailure
          : IncidentSubmissionState.retryableFailure;
      return false;
    } catch (e) {
      _errorMessage = 'Failed to submit incident: $e';
      _submissionState = IncidentSubmissionState.retryableFailure;
      return false;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  /// Update optional details after submission without creating duplicate incidents (Requirement 3C)
  Future<bool> updateSubmittedIncidentOptionalDetails({
    int? injuries,
    int? trapped,
    int? affected,
    List<String>? hazards,
    String? additionalNotes,
    List<String>? newMediaPaths,
    String? token,
  }) async {
    if (_submittedReport == null) return false;

    try {
      if (_submittedReport!.id.isNotEmpty) {
        final updated = await _repository.updateIncidentDetails(
          _submittedReport!.id,
          injuriesCount: injuries,
          trappedPeopleCount: trapped,
          estimatedPeopleAffected: affected,
          hazards: hazards,
          additionalNotes: additionalNotes,
          token: token,
        );

        if (newMediaPaths != null && newMediaPaths.isNotEmpty) {
          for (final path in newMediaPaths) {
            await _repository.uploadIncidentMedia(
              incidentId: _submittedReport!.id,
              filePath: path,
              token: token,
            );
          }
        }

        if (updated != null) {
          _submittedReport = updated;
          notifyListeners();
          return true;
        }
      }
    } catch (e) {
      debugPrint('⚠️ Error updating incident optional details: $e');
    }
    return false;
  }

  /// Synchronize pending offline reports
  Future<int> syncOfflineReports({String? token}) async {
    final synced = await _repository.syncOfflineQueue(token: token);
    if (synced > 0 && _submittedReport != null && _submittedReport!.isOfflineQueued) {
      if (_submittedReport!.id.isNotEmpty) {
        await fetchReportStatus(_submittedReport!.id);
      }
    }
    return synced;
  }

  /// Refresh status of a submitted incident from backend
  Future<void> fetchReportStatus(String incidentId) async {
    try {
      final updated = await _repository.getIncidentReport(incidentId);
      if (updated != null) {
        _submittedReport = updated;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('⚠️ Fetch report status error: $e');
    }
  }

  @visibleForTesting
  void setSubmittedReportForTesting(IncidentReportModel report) {
    _submittedReport = report;
    _submissionState = report.isOfflineQueued
        ? IncidentSubmissionState.queuedOfflineGeneric
        : IncidentSubmissionState.submittedOnline;
    notifyListeners();
  }

  /// Reset form for new report
  void resetForm() {
    _title = '';
    _description = '';
    _incidentType = 'FIRE';
    _severity = 'P2_HIGH';
    _isAnonymous = true;
    _mediaFilePaths.clear();
    _aiTriage = null;
    _errorMessage = null;
    _voiceError = null;
    _submittedReport = null;
    _submissionState = IncidentSubmissionState.idle;
    notifyListeners();
  }
}
