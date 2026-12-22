import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'dart:async';
import '../models/alert_model.dart';
import '../models/incident_report_model.dart';
import '../repositories/disaster_repository.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../services/local_storage_service.dart';
import '../services/sensor_service.dart';
import '../services/offline_sms_service.dart';

class EmergencyProvider extends ChangeNotifier {
  final stt.SpeechToText _speechToText = stt.SpeechToText();
  final SensorService _sensorService = SensorService();

  // Speech recognition & Voice SOS
  bool _isListening = false;
  bool _isSpeechInitialized = false;
  String _recognizedText = '';
  String _manualMessage = '';
  String? _voiceError;
  bool _isVoiceProcessing = false;
  IncidentAiAnalysisData? _voiceAiAnalysis;
  IncidentReportModel? _lastVoiceIncident;

  // Alert state
  AlertModel? _currentAlert;
  List<AlertModel> _activeAlerts = [];
  bool _isAlertCreating = false;
  String? _alertError;
  int _alertCountdown = 0;
  LocationSnapshot? _lastLocationSnapshot;
  IncidentReportModel? _lastSubmittedIncident;

  // Sensors
  bool _sensorListeningActive = false;

  // Sync & Tracking
  Timer? _syncTimer;
  StreamSubscription<({double latitude, double longitude})>? _trackingSub;
  bool _isAcquiringGps = false;

  // Getters
  bool get isListening => _isListening;
  bool get isSpeechInitialized => _isSpeechInitialized;
  String get recognizedText => _recognizedText;
  String get manualMessage => _manualMessage;
  String? get voiceError => _voiceError;
  bool get isVoiceProcessing => _isVoiceProcessing;
  IncidentAiAnalysisData? get voiceAiAnalysis => _voiceAiAnalysis;
  IncidentReportModel? get lastVoiceIncident => _lastVoiceIncident;
  
  AlertModel? get currentAlert => _currentAlert;
  List<AlertModel> get activeAlerts => _activeAlerts;
  bool get isAlertCreating => _isAlertCreating;
  bool get isAlertActive => _currentAlert != null && _currentAlert!.status != 'cancelled' && _currentAlert!.status != 'resolved';
  String? get alertError => _alertError;
  int get alertCountdown => _alertCountdown;
  bool get hasSensorDetection => _sensorListeningActive;
  LocationSnapshot? get lastLocationSnapshot => _lastLocationSnapshot;
  IncidentReportModel? get lastSubmittedIncident => _lastSubmittedIncident;
  bool get isAcquiringGps => _isAcquiringGps;
  bool get isLiveTrackingActive => _trackingSub != null;

  void clearVoiceError() {
    _voiceError = null;
    notifyListeners();
  }

  void updateRecognizedText(String text) {
    _recognizedText = text;
    notifyListeners();
  }

  /// Initialize speech recognition
  Future<void> initializeSpeech() async {
    if (!_isSpeechInitialized) {
      try {
        _isSpeechInitialized = await _speechToText.initialize(
          onStatus: (status) {
            if (status == 'notListening' || status == 'done') {
              _isListening = false;
            } else if (status == 'listening') {
              _isListening = true;
            }
            notifyListeners();
          },
          onError: (errorNotification) {
            debugPrint('🔊 Speech error: ${errorNotification.errorMsg}');
            _isListening = false;
            _voiceError = errorNotification.errorMsg;
            notifyListeners();
          },
        );
        notifyListeners();
        debugPrint('✅ Speech recognition initialized');
      } catch (e) {
        _voiceError = 'Speech init error: $e';
        debugPrint('❌ Speech init error: $e');
      }
    }
  }

  /// Start Speech Recognition specifically for Voice SOS
  Future<bool> startVoiceSosListening({Function(String text)? onTextCaptured}) async {
    _voiceError = null;
    _recognizedText = '';
    notifyListeners();

    if (!_isSpeechInitialized) {
      try {
        _isSpeechInitialized = await _speechToText.initialize(
          onStatus: (status) {
            if (status == 'notListening' || status == 'done') {
              _isListening = false;
            } else if (status == 'listening') {
              _isListening = true;
            }
            notifyListeners();
          },
          onError: (errorNotification) {
            debugPrint('🔊 Voice SOS speech error: ${errorNotification.errorMsg}');
            _isListening = false;
            _voiceError = errorNotification.errorMsg;
            notifyListeners();
          },
        );
      } catch (e) {
        _voiceError = 'Speech recognition initialization failed: $e';
        notifyListeners();
        return false;
      }
    }

    if (!_isSpeechInitialized) {
      _voiceError = 'Microphone permission denied or speech recognition unavailable.';
      notifyListeners();
      return false;
    }

    try {
      _isListening = true;
      notifyListeners();
      await _speechToText.listen(
        onResult: (result) {
          _recognizedText = result.recognizedWords;
          if (onTextCaptured != null) {
            onTextCaptured(_recognizedText);
          }
          notifyListeners();
        },
      );
      return true;
    } catch (e) {
      _isListening = false;
      _voiceError = 'Could not start microphone listener: $e';
      notifyListeners();
      return false;
    }
  }

  /// Stop Speech Recognition for Voice SOS
  Future<void> stopVoiceSosListening() async {
    if (_isListening) {
      try {
        await _speechToText.stop();
      } catch (_) {}
      _isListening = false;
      notifyListeners();
    }
  }

  /// Toggle listening
  Future<void> toggleListening() async {
    if (!_isSpeechInitialized) {
      await initializeSpeech();
    }

    if (_isListening) {
      await _speechToText.stop();
      _isListening = false;
    } else {
      _isListening = true;
      await _speechToText.listen(
        onResult: (result) {
          _recognizedText = result.recognizedWords;

          final lowerText = _recognizedText.toLowerCase();
          if (lowerText.contains('help') || 
              lowerText.contains('save me') || 
              lowerText.contains('emergency')) {
            _speechToText.stop();
            _isListening = false;
            submitVoiceSosReport(
              spokenText: _recognizedText,
              userId: 'current_user_id',
            );
          }
          notifyListeners();
        },
      );
    }
    notifyListeners();
  }

  /// Process spoken text through AI Incident Analysis and submit Voice SOS
  Future<IncidentReportModel?> submitVoiceSosReport({
    String? spokenText,
    String? userId,
    String? token,
  }) async {
    final text = (spokenText ?? _recognizedText).trim();
    if (text.isEmpty) {
      _voiceError = 'No spoken incident description captured. Please speak or report manually.';
      notifyListeners();
      return null;
    }

    _isVoiceProcessing = true;
    _voiceError = null;
    notifyListeners();

    try {
      // 1. Analyze spoken text via AI service
      IncidentAiAnalysisData? aiResult;
      try {
        aiResult = await ApiService.analyzeIncidentText(text, token: token);
      } catch (e) {
        debugPrint('⚠️ Voice AI analysis network error: $e');
      }

      // 2. Documented Fallback heuristics if AI service is offline
      if (aiResult == null) {
        final lower = text.toLowerCase();
        String fallbackType = 'OTHER';
        if (lower.contains('fire') || lower.contains('blaze') || lower.contains('smoke') || lower.contains('flame') || lower.contains('burn')) {
          fallbackType = 'FIRE';
        } else if (lower.contains('flood') || lower.contains('water') || lower.contains('drown') || lower.contains('submerged') || lower.contains('rain')) {
          fallbackType = 'FLOOD';
        } else if (lower.contains('medic') || lower.contains('heart') || lower.contains('bleed') || lower.contains('injur') || lower.contains('unconscious') || lower.contains('stroke') || lower.contains('ambulance') || lower.contains('attack') || lower.contains('chok')) {
          fallbackType = 'MEDICAL';
        } else if (lower.contains('accident') || lower.contains('crash') || lower.contains('collision') || lower.contains('vehicle') || lower.contains('overturned') || lower.contains('hit and run')) {
          fallbackType = 'ROAD_ACCIDENT';
        } else if (lower.contains('collaps') || lower.contains('earthquake') || lower.contains('rubble') || lower.contains('trapped') || lower.contains('debris')) {
          fallbackType = 'BUILDING_COLLAPSE';
        }

        aiResult = IncidentAiAnalysisData(
          summary: text,
          incidentType: fallbackType,
          severity: 'P1_CRITICAL',
          confidence: 0.80,
          assessmentReason: 'Voice SOS emergency intake analyzed via local safety heuristics (AI Analysis Offline Fallback).',
          recommendedActions: [
            fallbackType == 'FIRE'
                ? 'Alert Fire & Rescue (+91 9019075061)'
                : fallbackType == 'MEDICAL'
                    ? 'Alert Medical & EMS (+91 7975419194)'
                    : 'Dispatch nearest emergency responders',
            'Verify caller safety and coordinates',
          ],
        );
      }

      _voiceAiAnalysis = aiResult;

      // 3. Acquire best available location
      LocationSnapshot locSnap;
      try {
        locSnap = await LocationService.getBestAvailableLocation();
      } catch (_) {
        locSnap = const LocationSnapshot.unavailable();
      }
      _lastLocationSnapshot = locSnap;

      final double lat = (locSnap.isAvailable && locSnap.latitude != null) ? locSnap.latitude! : 0.0;
      final double lng = (locSnap.isAvailable && locSnap.longitude != null) ? locSnap.longitude! : 0.0;
      final double accuracy = (locSnap.isAvailable && locSnap.accuracy != null) ? locSnap.accuracy! : 0.0;
      final timestamp = DateTime.now();
      final uId = userId ?? 'current_user_id';
      final clientIncidentId = 'voice_${uId}_${timestamp.millisecondsSinceEpoch}';

      final incidentType = (aiResult.incidentType.isNotEmpty && aiResult.incidentType != 'UNKNOWN')
          ? aiResult.incidentType
          : 'OTHER';
      final severity = aiResult.severity.isNotEmpty ? aiResult.severity : 'P1_CRITICAL';

      // 4. Populate IncidentReportModel with real voice transcript & AI analysis
      final incidentReport = IncidentReportModel(
        id: '',
        publicIncidentId: 'INC-PENDING',
        clientIncidentId: clientIncidentId,
        title: 'VOICE SOS: $incidentType',
        incidentType: incidentType,
        description: text,
        voiceTranscript: text,
        severity: severity,
        source: 'VOICE',
        locationName: locSnap.isAvailable ? 'Live Voice SOS Sector' : 'Acquiring GPS fix...',
        latitude: lat,
        longitude: lng,
        locationAccuracy: accuracy,
        isLocationStale: locSnap.isStale,
        hasLocation: locSnap.isAvailable,
        dispatchStatus: 'LOCALLY_QUEUED',
        reportedByUserId: uId,
        reporterName: 'Voice SOS Citizen',
        reportedAt: timestamp,
        aiAnalysisStatus: 'COMPLETED',
        aiAnalysis: aiResult,
      );

      // 5. Submit through existing incident submission workflow (WAL persistence + offline SMS fallback)
      IncidentReportModel repoResult;
      try {
        repoResult = await const DisasterRepository().submitIncidentReport(incidentReport);
      } catch (e) {
        debugPrint('⚠️ Incident repository exception, falling back to local queued report: $e');
        repoResult = incidentReport.copyWith(
          isOfflineQueued: true,
          dispatchStatus: 'LOCALLY_QUEUED',
        );
      }

      if (!repoResult.isOfflineQueued && repoResult.id.isNotEmpty) {
        try {
          await ApiService.distributeIncidentReport(incident: repoResult);
        } catch (e) {
          debugPrint('⚠️ Distribution API warning: $e');
        }
      }

      // 6. Update local alert state
      _lastSubmittedIncident = repoResult;
      _lastVoiceIncident = repoResult;
      final alertId = '${uId}_${timestamp.millisecondsSinceEpoch}';
      _currentAlert = AlertModel(
        id: alertId,
        userId: uId,
        triggerType: 'voice',
        message: 'VOICE SOS: $incidentType - $text',
        latitude: lat,
        longitude: lng,
        status: 'pending',
        createdAt: timestamp,
        severity: severity == 'P1_CRITICAL' ? 5 : 4,
        synced: !repoResult.isOfflineQueued,
      );
      try {
        await LocalStorageService.saveAlert(_currentAlert!);
      } catch (e) {
        debugPrint('⚠️ LocalStorage saveAlert warning: $e');
      }

      _isListening = false;
      try {
        await _speechToText.stop();
      } catch (_) {}

      notifyListeners();
      return repoResult;
    } catch (e) {
      _voiceError = 'Voice SOS submission failed: $e';
      notifyListeners();
      return null;
    } finally {
      _isVoiceProcessing = false;
      notifyListeners();
    }
  }

  /// Update manual message
  void updateManualMessage(String message) {
    _manualMessage = message;
    notifyListeners();
  }

  /// Start sensor monitoring
  void startSensorMonitoring() {
    if (_sensorListeningActive) return;

    _sensorService.onSensorEvent = (triggerType) {
      debugPrint('📡 Sensor event detected: $triggerType');
      triggerEmergency(
        source: triggerType,
        message: 'Emergency detected via $triggerType sensor',
        userId: 'current_user_id',
      );
    };

    _sensorService.startListening();
    _sensorListeningActive = true;
    notifyListeners();
    debugPrint('📡 Sensor monitoring started');
  }

  /// Stop sensor monitoring
  void stopSensorMonitoring() {
    _sensorService.stopListening();
    _sensorListeningActive = false;
    notifyListeners();
    debugPrint('📡 Sensor monitoring stopped');
  }

  /// Create emergency alert with non-blocking location capture (Priority 3, 4):
  /// - Persists the SOS locally immediately (<100ms) without blocking on GPS.
  /// - Submits to local Write-Ahead Log before network transmission.
  /// - Rejects (0,0) as valid coordinates and avoids inventing coordinates.
  /// - Launches asynchronous GPS acquisition if initial coordinates are absent.
  /// - Synchronizes with dual-backend (Express & FastAPI) once coordinates lock.
  Future<void> triggerEmergency({
    required String source,
    required String message,
    required String userId,
    double? latitude,
    double? longitude,
    String? imagePath,
  }) async {
    if (_isAlertCreating) return;
    
    _isAlertCreating = true;
    _alertError = null;
    notifyListeners();

    try {
      final bool hasInitialValidCoords = latitude != null &&
          longitude != null &&
          !(latitude == 0.0 && longitude == 0.0);

      LocationSnapshot locSnapshot;
      if (hasInitialValidCoords) {
        locSnapshot = LocationSnapshot(
          latitude: latitude,
          longitude: longitude,
          accuracy: 15.0,
          timestamp: DateTime.now(),
          isStale: false,
          isAvailable: true,
        );
      } else {
        locSnapshot = const LocationSnapshot.unavailable();
      }
      _lastLocationSnapshot = locSnapshot;

      final double lat = hasInitialValidCoords ? latitude : 0.0;
      final double lng = hasInitialValidCoords ? longitude : 0.0;
      final timestamp = DateTime.now();
      final alertId = '${userId}_${timestamp.millisecondsSinceEpoch}';

      final alertMsg = message.trim().isNotEmpty
          ? message.trim()
          : (hasInitialValidCoords 
              ? 'Emergency SOS (Live GPS)' 
              : 'Emergency SOS (Acquiring GPS fix...)');

      _currentAlert = AlertModel(
        id: alertId,
        userId: userId,
        triggerType: source,
        message: alertMsg,
        latitude: lat,
        longitude: lng,
        status: 'pending',
        createdAt: timestamp,
        severity: 5,
        synced: false,
      );

      // 1. Immediate local durable persistence before any network dependency
      await LocalStorageService.saveAlert(_currentAlert!);
      debugPrint('💾 SOS Alert saved locally: $alertId');

      // 2. Submit to FastAPI incident intake (Write-Ahead Log)
      final clientIncidentId = 'sos_${userId}_${timestamp.millisecondsSinceEpoch}';
      final bool isVoice = source.toLowerCase() == 'voice';
      final incidentReport = IncidentReportModel(
        id: '',
        publicIncidentId: 'INC-PENDING',
        clientIncidentId: clientIncidentId,
        title: isVoice ? 'VOICE SOS' : 'CRITICAL ONE-TAP SOS',
        incidentType: 'OTHER',
        description: alertMsg,
        voiceTranscript: isVoice ? alertMsg : null,
        severity: 'P1_CRITICAL',
        source: isVoice ? 'VOICE' : 'SOS',
        locationName: hasInitialValidCoords ? 'Live GPS Sector' : 'Acquiring GPS fix...',
        latitude: lat,
        longitude: lng,
        locationAccuracy: hasInitialValidCoords ? 15.0 : 0.0,
        isLocationStale: false,
        hasLocation: hasInitialValidCoords,
        dispatchStatus: 'LOCALLY_QUEUED',
        reportedByUserId: userId,
        reporterName: 'Emergency Citizen',
        reportedAt: timestamp,
      );

      try {
        final repoResult = await const DisasterRepository().submitIncidentReport(incidentReport);
        if (!repoResult.isOfflineQueued && repoResult.id.isNotEmpty) {
          // Online distribution workflow
          await ApiService.distributeIncidentReport(incident: repoResult);
          _lastSubmittedIncident = repoResult.copyWith(
            deliveryChannel: 'ONLINE_PUSH_SMS',
            notificationDeliveryStatus: 'PROVIDER_ACCEPTED',
          );
        } else {
          // Offline cellular SMS fallback workflow
          final smsRes = await OfflineSmsService.dispatchCellularSmsFallback(incident: incidentReport);
          if (smsRes.smsAttemptedLocally) {
            _lastSubmittedIncident = repoResult.copyWith(
              deliveryChannel: 'CELLULAR_SMS',
              smsAttemptedLocally: true,
              notificationDeliveryStatus: smsRes.status,
            );
            await LocalStorageService.updateOfflineItem(
              id: incidentReport.clientIncidentId,
              updatedPayload: _lastSubmittedIncident!.toMap(),
            );
          } else {
            final isDenied = smsRes.status == 'BLOCKED_PERMISSION' || smsRes.status == 'PERMISSION_DENIED';
            _lastSubmittedIncident = repoResult.copyWith(
              deliveryChannel: 'LOCAL_PENDING_SYNC',
              smsAttemptedLocally: false,
              notificationDeliveryStatus: isDenied
                  ? 'BLOCKED_PERMISSION'
                  : (smsRes.status == 'CELLULAR_UNAVAILABLE' ? 'FAILED' : 'QUEUED'),
            );
          }
        }
        debugPrint('✅ SOS Incident registered in dispatch pipeline: ${_lastSubmittedIncident?.publicIncidentId}');
      } catch (fastApiErr) {
        debugPrint('⚠️ FastAPI SOS submission note: $fastApiErr');
      }

      // 3. Submit to Express alerts if initial coordinates or pending queue
      try {
        final apiAlert = await ApiService.sendAlert(
          userId: userId,
          triggerType: source,
          message: _currentAlert!.message,
          latitude: lat,
          longitude: lng,
        );

        if (apiAlert != null) {
          _currentAlert = _currentAlert!.copyWith(
            id: apiAlert.id,
            synced: true,
            status: 'active',
          );
          await LocalStorageService.markAlertSynced(alertId);
          debugPrint('✅ SOS Alert delivered to Express: ${apiAlert.id}');
        }
      } catch (exprErr) {
        debugPrint('⚠️ Express alert error: $exprErr');
      }

      _activeAlerts = [_currentAlert!, ..._activeAlerts];
      _startAlertCountdown();
      _startSyncRetry();

      // 4. If initial coordinates were absent or (0,0), launch background GPS acquisition
      if (!hasInitialValidCoords) {
        _isAcquiringGps = true;
        unawaited(_acquireAndSyncGpsLocation(
          alertId: alertId,
          clientIncidentId: clientIncidentId,
          userId: userId,
          baseMessage: message.trim(),
          source: source,
        ));
      }

    } catch (e) {
      _alertError = 'Failed to create alert: $e';
      debugPrint('❌ Alert creation error: $e');
    } finally {
      _isAlertCreating = false;
      notifyListeners();
    }
  }

  /// Asynchronous background GPS acquisition that updates local state and syncs to backend
  Future<void> _acquireAndSyncGpsLocation({
    required String alertId,
    required String clientIncidentId,
    required String userId,
    required String baseMessage,
    required String source,
  }) async {
    try {
      _isAcquiringGps = true;
      notifyListeners();

      final locSnapshot = await LocationService.getBestAvailableLocation(
        freshTimeout: const Duration(seconds: 8),
      );
      _lastLocationSnapshot = locSnapshot;
      _isAcquiringGps = false;

      final bool hasFresh = locSnapshot.isAvailable &&
          locSnapshot.latitude != null &&
          locSnapshot.longitude != null &&
          !(locSnapshot.latitude == 0.0 && locSnapshot.longitude == 0.0);

      if (hasFresh && _currentAlert != null && isAlertActive) {
        final double lat = locSnapshot.latitude!;
        final double lng = locSnapshot.longitude!;
        final String statusDesc = locSnapshot.isStale
            ? 'Emergency SOS (Cached location)'
            : 'Emergency SOS (Live GPS)';
        final String finalMsg = baseMessage.isNotEmpty ? baseMessage : statusDesc;

        _currentAlert = _currentAlert!.copyWith(
          latitude: lat,
          longitude: lng,
          message: finalMsg,
        );
        await LocalStorageService.saveAlert(_currentAlert!);

        if (_lastSubmittedIncident != null) {
          _lastSubmittedIncident = _lastSubmittedIncident!.copyWith(
            latitude: lat,
            longitude: lng,
            hasLocation: true,
            isLocationStale: locSnapshot.isStale,
            locationAccuracy: locSnapshot.accuracy ?? 15.0,
            locationName: locSnapshot.isStale
                ? 'Last Known Location (Stale)'
                : 'Live GPS Sector',
          );
        }

        // Transmit updated coordinates to Express
        try {
          await ApiService.sendAlert(
            userId: userId,
            triggerType: source,
            message: finalMsg,
            latitude: lat,
            longitude: lng,
          );
        } catch (_) {}

        debugPrint('📍 Background GPS fix acquired: ($lat, $lng, stale: ${locSnapshot.isStale})');
      }
    } catch (e) {
      debugPrint('⚠️ Background GPS acquisition failed: $e');
      _isAcquiringGps = false;
    } finally {
      notifyListeners();
    }
  }

  /// Manually refresh or re-acquire GPS fix
  Future<void> refreshLocation() async {
    if (_currentAlert == null) return;
    _isAcquiringGps = true;
    notifyListeners();

    try {
      final locSnapshot = await LocationService.getBestAvailableLocation(
        freshTimeout: const Duration(seconds: 6),
      );
      _lastLocationSnapshot = locSnapshot;

      if (locSnapshot.isLiveGps && _currentAlert != null) {
        _currentAlert = _currentAlert!.copyWith(
          latitude: locSnapshot.latitude!,
          longitude: locSnapshot.longitude!,
        );
        await LocalStorageService.saveAlert(_currentAlert!);
        if (_lastSubmittedIncident != null) {
          _lastSubmittedIncident = _lastSubmittedIncident!.copyWith(
            latitude: locSnapshot.latitude!,
            longitude: locSnapshot.longitude!,
            hasLocation: true,
            isLocationStale: false,
            locationAccuracy: locSnapshot.accuracy ?? 15.0,
          );
        }
      }
    } catch (e) {
      debugPrint('⚠️ Refresh location error: $e');
    } finally {
      _isAcquiringGps = false;
      notifyListeners();
    }
  }

  /// Start controlled live tracking subscription during active tracking
  void startLiveTracking() {
    if (_trackingSub != null || !isAlertActive) return;

    _trackingSub = LocationService.getLocationStream(
      updateInterval: const Duration(seconds: 12),
    ).listen(
      (pos) async {
        if (!isAlertActive || _currentAlert == null) {
          stopLiveTracking();
          return;
        }

        if (pos.latitude == 0.0 && pos.longitude == 0.0) return;

        final double oldLat = _currentAlert!.latitude;
        final double oldLng = _currentAlert!.longitude;

        // Only update if moved more than 15 meters
        if (oldLat != 0.0 && oldLng != 0.0) {
          final distKm = LocationService.calculateDistance(
            lat1: oldLat,
            lng1: oldLng,
            lat2: pos.latitude,
            lng2: pos.longitude,
          );
          if (distKm < 0.015) return; // Under 15m change
        }

        _lastLocationSnapshot = LocationSnapshot(
          latitude: pos.latitude,
          longitude: pos.longitude,
          accuracy: 12.0,
          timestamp: DateTime.now(),
          isStale: false,
          isAvailable: true,
        );

        _currentAlert = _currentAlert!.copyWith(
          latitude: pos.latitude,
          longitude: pos.longitude,
        );
        await LocalStorageService.saveAlert(_currentAlert!);

        if (_lastSubmittedIncident != null) {
          _lastSubmittedIncident = _lastSubmittedIncident!.copyWith(
            latitude: pos.latitude,
            longitude: pos.longitude,
            hasLocation: true,
            isLocationStale: false,
          );
        }

        notifyListeners();
        debugPrint('📡 Live GPS location updated: (${pos.latitude}, ${pos.longitude})');
      },
      onError: (err) {
        debugPrint('⚠️ Live GPS tracking error: $err');
      },
    );
  }

  /// Stop live tracking subscription and release resources
  void stopLiveTracking() {
    _trackingSub?.cancel();
    _trackingSub = null;
  }

  Timer? _countdownTimer;

  void _startAlertCountdown() {
    _countdownTimer?.cancel();
    _alertCountdown = 30;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_alertCountdown > 0) {
        _alertCountdown--;
        notifyListeners();
      } else {
        timer.cancel();
        _countdownTimer = null;
      }
    });
  }

  void _startSyncRetry() {
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(const Duration(seconds: 30), (timer) async {
      final unsynced = await LocalStorageService.getUnsyncedAlerts();
      
      for (var alert in unsynced) {
        final apiAlert = await ApiService.sendAlert(
          userId: alert.userId,
          triggerType: alert.triggerType,
          message: alert.message,
          latitude: alert.latitude,
          longitude: alert.longitude,
        );

        if (apiAlert != null) {
          await LocalStorageService.markAlertSynced(alert.id);
          debugPrint('✅ Offline alert synced: ${alert.id}');
        }
      }

      if (unsynced.isEmpty) {
        timer.cancel();
      }
    });
  }

  Future<void> cancelCurrentAlert({String? reason}) async {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    if (_currentAlert == null) return;
    stopLiveTracking();

    try {
      final success = await ApiService.cancelAlert(
        alertId: _currentAlert!.id,
        reason: reason ?? 'User cancelled',
      );

      if (success) {
        _currentAlert = _currentAlert!.copyWith(status: 'cancelled');
        debugPrint('✅ Alert cancelled: ${_currentAlert!.id}');
      }
    } catch (e) {
      debugPrint('❌ Cancel alert error: $e');
    } finally {
      notifyListeners();
    }
  }

  Future<void> updateAlertStatus(String alertId, String newStatus) async {
    try {
      final success = await ApiService.updateAlertStatus(
        alertId: alertId,
        status: newStatus,
      );

      if (success) {
        if (_currentAlert?.id == alertId) {
          _currentAlert = _currentAlert!.copyWith(status: newStatus);
        }
        
        final index = _activeAlerts.indexWhere((a) => a.id == alertId);
        if (index >= 0) {
          _activeAlerts[index] = _activeAlerts[index].copyWith(status: newStatus);
        }

        debugPrint('✅ Alert status updated: $alertId -> $newStatus');
      }
    } catch (e) {
      debugPrint('❌ Update status error: $e');
    } finally {
      notifyListeners();
    }
  }

  Future<void> fetchActiveAlerts(String userId) async {
    try {
      _activeAlerts = await ApiService.getAlerts(
        userId: userId,
        status: 'active',
      );
      debugPrint('✅ Fetched ${_activeAlerts.length} active alerts');
    } catch (e) {
      debugPrint('❌ Fetch alerts error: $e');
    } finally {
      notifyListeners();
    }
  }

  void clearError() {
    _alertError = null;
    notifyListeners();
  }

  @override
  void dispose() {
    stopLiveTracking();
    _countdownTimer?.cancel();
    _syncTimer?.cancel();
    _speechToText.stop();
    _sensorService.stopListening();
    super.dispose();
  }
}
