import 'dart:convert';

/// Authoritative categorization of incident authenticity and origin
enum IncidentProvenance {
  /// Genuine citizen or field emergency with valid operational metadata
  operational,

  /// Positively identified automated integration test, simulator run, or demo harness
  testOrSimulation,

  /// Incomplete or ambiguous metadata; strictly excluded from live operational counts
  unknown,
}

class IncidentMediaItem {
  final String id;
  final String mediaType; // 'image', 'video'
  final String objectKey;
  final String originalFilename;
  final String mimeType;
  final int fileSize;
  final String? localFilePath;
  final DateTime createdAt;

  IncidentMediaItem({
    required this.id,
    this.mediaType = 'image',
    this.objectKey = '',
    required this.originalFilename,
    this.mimeType = 'image/jpeg',
    this.fileSize = 0,
    this.localFilePath,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'media_type': mediaType,
      'object_key': objectKey,
      'original_filename': originalFilename,
      'mime_type': mimeType,
      'file_size': fileSize,
      'local_file_path': localFilePath,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory IncidentMediaItem.fromMap(Map<String, dynamic> map) {
    return IncidentMediaItem(
      id: map['id']?.toString() ?? '',
      mediaType: map['media_type'] ?? map['mediaType'] ?? 'image',
      objectKey: map['object_key'] ?? map['objectKey'] ?? '',
      originalFilename: map['original_filename'] ?? map['originalFilename'] ?? 'evidence.jpg',
      mimeType: map['mime_type'] ?? map['mimeType'] ?? 'image/jpeg',
      fileSize: (map['file_size'] as num?)?.toInt() ?? (map['fileSize'] as num?)?.toInt() ?? 0,
      localFilePath: map['local_file_path'] ?? map['localFilePath'],
      createdAt: map['created_at'] != null 
          ? DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now() 
          : DateTime.now(),
    );
  }
}

class IncidentAiAnalysisData {
  final String summary;
  final String incidentType;
  final String severity;
  final double confidence; // 0.0 to 1.0
  final int? peopleAffected;
  final List<String> hazards;
  final List<String> requiredResources;
  final List<String> recommendedActions;
  final String? assessmentReason;

  IncidentAiAnalysisData({
    required this.summary,
    this.incidentType = 'UNKNOWN',
    this.severity = 'P3_MODERATE',
    this.confidence = 0.85,
    this.peopleAffected,
    this.hazards = const [],
    this.requiredResources = const [],
    this.recommendedActions = const [],
    this.assessmentReason,
  });

  Map<String, dynamic> toMap() {
    return {
      'summary': summary,
      'incident_type': incidentType,
      'severity': severity,
      'severity_confidence': confidence,
      'people_affected': peopleAffected,
      'hazards': hazards,
      'required_resources': requiredResources,
      'recommended_actions': recommendedActions,
      'assessment_reason': assessmentReason,
    };
  }

  factory IncidentAiAnalysisData.fromMap(Map<String, dynamic> map) {
    List<String> parseList(dynamic val) {
      if (val is List) return val.map((e) => e.toString()).toList();
      return [];
    }

    double conf = 0.85;
    if (map['severity_confidence'] != null) {
      conf = (map['severity_confidence'] as num).toDouble();
      if (conf > 1.0) conf = conf / 100.0;
    } else if (map['confidence'] != null) {
      conf = (map['confidence'] as num).toDouble();
      if (conf > 1.0) conf = conf / 100.0;
    }

    return IncidentAiAnalysisData(
      summary: map['summary']?.toString() ?? 'AI analysis completed.',
      incidentType: map['incident_type']?.toString() ?? 'UNKNOWN',
      severity: map['severity']?.toString() ?? 'P3_MODERATE',
      confidence: conf.clamp(0.0, 1.0),
      peopleAffected: (map['people_affected'] as num?)?.toInt(),
      hazards: parseList(map['hazards']),
      requiredResources: parseList(map['required_resources'] ?? map['requiredResources']),
      recommendedActions: parseList(map['recommended_actions'] ?? map['recommendedActions']),
      assessmentReason: map['assessment_reason']?.toString(),
    );
  }

  factory IncidentAiAnalysisData.fromJsonString(String jsonStr) {
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is Map<String, dynamic>) {
        return IncidentAiAnalysisData.fromMap(decoded);
      }
    } catch (_) {}
    return IncidentAiAnalysisData(summary: jsonStr);
  }
}

class IncidentReportModel {
  final String id;
  final String publicIncidentId;
  final String clientIncidentId; // Idempotency key for offline sync
  final String title;
  final String incidentType; // FIRE, FLOOD, EARTHQUAKE, LANDSLIDE, ROAD_ACCIDENT, BUILDING_COLLAPSE, CYCLONE, STORM, MEDICAL, MISSING_PERSON, OTHER
  final String description;
  final String severity; // P1_CRITICAL, P2_HIGH, P3_MODERATE, P4_LOW
  final double? severityConfidence;
  final String status; // REPORTED, STRUCTURED, ASSESSING, AWAITING_RESPONSE, ASSIGNED, EN_ROUTE, ARRIVED, RESPONDING, RESOLVED, CLOSED, CANCELLED
  final String source; // SOS, TEXT, VOICE, IMAGE, VIDEO, MEDIA, MULTIMODAL, MANUAL
  final String locationName;
  final double latitude;
  final double longitude;
  final double locationAccuracy;
  final bool isLocationStale;
  final bool hasLocation;
  final String dispatchStatus; // LOCALLY_QUEUED, SYNCHRONIZING, BACKEND_CONFIRMED, AWAITING_DISPATCH, ASSIGNMENT_CREATED, RESPONDER_NOTIFIED, RESPONDER_ACKNOWLEDGED, EN_ROUTE, ARRIVED, RESPONDING, RESOLVED, FAILED
  final int? injuriesCount;
  final int? trappedPeopleCount;
  final int? estimatedPeopleAffected;
  final List<String> hazards;
  final String? additionalNotes;
  final String? voiceTranscript;
  final String? reportedByUserId;
  final String reporterName;
  final List<IncidentMediaItem> mediaItems;
  final String aiAnalysisStatus; // PENDING, COMPLETED, UNAVAILABLE
  final IncidentAiAnalysisData? aiAnalysis;
  final DateTime reportedAt;
  final DateTime? locationAcquiredAt;
  final DateTime? updatedAt;
  final bool isOfflineQueued;
  final String deliveryChannel; // ONLINE_PUSH_SMS, CELLULAR_SMS, LOCAL_PENDING_SYNC
  final bool smsAttemptedLocally; // Prevents duplicate remote SMS on reconnect sync
  final String notificationDeliveryStatus; // QUEUED, SENDING, PROVIDER_ACCEPTED, DELIVERED, FAILED, UNKNOWN
  final List<String> requiredServices;
  final List<Map<String, dynamic>> officialServices;
  final Map<String, dynamic>? assignment;
  final Map<String, dynamic>? channels;
  final List<Map<String, dynamic>> lifecycleHistory;

  IncidentReportModel({
    required this.id,
    required this.publicIncidentId,
    required this.clientIncidentId,
    required this.title,
    this.incidentType = 'OTHER',
    required this.description,
    this.severity = 'P2_HIGH',
    this.severityConfidence,
    this.status = 'AWAITING_RESPONSE',
    this.source = 'TEXT',
    this.locationName = 'Tiptur Emergency Sector',
    required this.latitude,
    required this.longitude,
    this.locationAccuracy = 15.0,
    this.isLocationStale = false,
    bool? hasLocation,
    String? dispatchStatus,
    this.injuriesCount,
    this.trappedPeopleCount,
    this.estimatedPeopleAffected,
    this.hazards = const [],
    this.additionalNotes,
    this.voiceTranscript,
    this.reportedByUserId,
    this.reporterName = 'Anonymous Citizen',
    this.mediaItems = const [],
    this.aiAnalysisStatus = 'PENDING',
    this.aiAnalysis,
    required this.reportedAt,
    this.locationAcquiredAt,
    this.updatedAt,
    this.isOfflineQueued = false,
    this.deliveryChannel = 'ONLINE_PUSH_SMS',
    this.smsAttemptedLocally = false,
    this.notificationDeliveryStatus = 'UNKNOWN',
    this.requiredServices = const [],
    this.officialServices = const [],
    this.assignment,
    this.channels,
    this.lifecycleHistory = const [],
  })  : hasLocation = hasLocation ?? (latitude != 0.0 || longitude != 0.0),
        dispatchStatus = dispatchStatus ?? (isOfflineQueued ? 'LOCALLY_QUEUED' : 'AWAITING_DISPATCH');

  bool get isAnonymous => reportedByUserId == null || reportedByUserId!.isEmpty || reporterName == 'Anonymous Citizen';
  bool get isCritical => severity == 'P1_CRITICAL';
  bool get hasAiAnalysis => aiAnalysisStatus == 'COMPLETED' && aiAnalysis != null;

  /// Categorization of incident origin based on verified provenance metadata
  IncidentProvenance get provenance {
    final t = title.toUpperCase();
    final d = description.toUpperCase();
    final cId = clientIncidentId.toLowerCase();
    final s = source.toUpperCase();
    final uId = (reportedByUserId ?? '').toLowerCase();

    // 1. Positive test / simulation markers across multiple metadata fields
    final bool hasTestClientKey = cId.startsWith('test-') ||
        cId.startsWith('test_') ||
        cId.startsWith('audit-') ||
        cId.startsWith('audit_') ||
        cId.startsWith('match_') ||
        cId.startsWith('patch_') ||
        cId.startsWith('e2e') ||
        cId.startsWith('p45_') ||
        cId.startsWith('p47_') ||
        cId.startsWith('p51_') ||
        cId.startsWith('phase') ||
        cId.startsWith('idemp_') ||
        cId.startsWith('sos_idemp_') ||
        cId.startsWith('opt_patch_') ||
        cId.startsWith('test_flow_') ||
        cId.startsWith('wal_recovery_') ||
        cId.startsWith('sync_lifecycle_') ||
        cId.contains('citizentest');

    final bool hasTestTitle = t.contains('TEST') ||
        t.contains('PHASE ') ||
        t.contains('PHASE_') ||
        t.contains('IDEMPOTEN') ||
        t.contains('MATCHING') ||
        t.contains('PATCH') ||
        t.contains('CONTROLLED') ||
        t.contains('HARNESS') ||
        t == 'UNKNOWN EMERGENCY';

    final bool hasTestDescription = d.contains('INTEGRATION TEST') ||
        d.contains('CONTROLLED TEST') ||
        d.contains('TEST HARNESS') ||
        d.contains('AUTOMATED TEST') ||
        d.contains('E2E VERIFICATION') ||
        d.contains('FOR PATCH TEST') ||
        d.contains('FOR MATCHING');

    final bool hasTestSource = s == 'MANUAL_TEST' || s == 'SYNTHETIC' || s == 'MOCK';
    final bool hasTestUser = uId.startsWith('test_') || uId.startsWith('e2e_') || uId.startsWith('mock_');

    if (hasTestClientKey || hasTestTitle || hasTestDescription || hasTestSource || hasTestUser) {
      return IncidentProvenance.testOrSimulation;
    }

    final bool hasValidOrigin = (cId.isNotEmpty && !hasTestClientKey) ||
        (publicIncidentId.isNotEmpty && !publicIncidentId.toUpperCase().contains('TEST') && !publicIncidentId.toUpperCase().contains('PENDING')) ||
        ((reportedByUserId ?? '').isNotEmpty && !hasTestUser);
    final bool hasAuthenticContent = description.trim().isNotEmpty && !hasTestDescription;
    final bool hasValidTimestamp = reportedAt.isAfter(DateTime(2025, 1, 1));
    final bool hasValidSource = s != 'MANUAL_TEST' && s != 'SYNTHETIC' && s != 'MOCK' && s != 'SIMULATION';

    if (hasValidOrigin && hasAuthenticContent && hasValidTimestamp && hasValidSource && (id.isNotEmpty || clientIncidentId.isNotEmpty)) {
      return IncidentProvenance.operational;
    }

    // 3. Fallback to unknown if metadata is incomplete, anonymous without client key, or ambiguous
    return IncidentProvenance.unknown;
  }

  /// Whether this incident is verified as a live operational emergency
  bool get isOperational => provenance == IncidentProvenance.operational;

  /// Distinguishes automated test runs and demo seed records from live citizen incidents
  bool get isDevelopmentOrTestRecord => provenance == IncidentProvenance.testOrSimulation;

  /// Format a genuinely unique offline public tracking ID from clientIncidentId
  /// Ensures unique nonce preservation rather than truncating to common timestamp prefix
  static String formatOfflinePublicId(String clientIncidentId) {
    if (clientIncidentId.isEmpty) return 'OFFLINE-PENDING';
    final parts = clientIncidentId.split('_');
    if (parts.length >= 3) {
      final suffix = parts.last.toUpperCase();
      return 'OFFLINE-$suffix';
    } else if (parts.length == 2 && parts[1].length >= 6) {
      final timeStr = parts[1];
      final suffix = timeStr.substring(timeStr.length - 6).toUpperCase();
      return 'OFFLINE-$suffix';
    }
    final clean = clientIncidentId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    final suffix = clean.length > 6 ? clean.substring(clean.length - 6).toUpperCase() : clean.toUpperCase();
    return 'OFFLINE-$suffix';
  }


  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'public_incident_id': publicIncidentId,
      'client_incident_id': clientIncidentId,
      'title': title,
      'incident_type': incidentType,
      'description': description,
      'severity': severity,
      'severity_confidence': severityConfidence,
      'status': status,
      'source': source,
      'location_name': locationName,
      'latitude': latitude,
      'longitude': longitude,
      'location_accuracy': locationAccuracy,
      'is_location_stale': isLocationStale,
      'has_location': hasLocation,
      'dispatch_status': dispatchStatus,
      'injuries_count': injuriesCount,
      'trapped_people_count': trappedPeopleCount,
      'estimated_people_affected': estimatedPeopleAffected,
      'hazards': hazards,
      'additional_notes': additionalNotes,
      'voice_transcript': voiceTranscript,
      'reported_by_user_id': reportedByUserId,
      'reporter_name': reporterName,
      'media_items': mediaItems.map((m) => m.toMap()).toList(),
      'ai_analysis_status': aiAnalysisStatus,
      'ai_analysis_data': aiAnalysis != null ? jsonEncode(aiAnalysis!.toMap()) : null,
      'reported_at': reportedAt.toIso8601String(),
      'location_acquired_at': locationAcquiredAt?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
      'is_offline_queued': isOfflineQueued,
      'delivery_channel': deliveryChannel,
      'sms_attempted_locally': smsAttemptedLocally,
      'notification_delivery_status': notificationDeliveryStatus,
    };
  }

  factory IncidentReportModel.fromMap(Map<String, dynamic> map, [String? docId]) {
    List<IncidentMediaItem> parsedMedia = [];
    if (map['media_items'] is List) {
      parsedMedia = (map['media_items'] as List)
          .map((m) => IncidentMediaItem.fromMap(m as Map<String, dynamic>))
          .toList();
    }

    final details = map['incidentDetails'] is Map ? Map<String, dynamic>.from(map['incidentDetails'] as Map) : null;
    final location = map['incidentLocation'] is Map ? Map<String, dynamic>.from(map['incidentLocation'] as Map) : null;

    final double lat = (map['latitude'] as num?)?.toDouble() ??
        (location?['latitude'] as num?)?.toDouble() ??
        0.0;
    final double lng = (map['longitude'] as num?)?.toDouble() ??
        (location?['longitude'] as num?)?.toDouble() ??
        0.0;
    final bool parsedHasLocation = (map['has_location'] as bool?) ??
        (map['hasLocation'] as bool?) ??
        (location?['isLocationAvailable'] as bool? ?? (lat != 0.0 || lng != 0.0));
    final bool parsedIsStale = (map['is_location_stale'] as bool?) ??
        (map['isLocationStale'] as bool?) ??
        false;
    final bool isQueued = (map['is_offline_queued'] as bool?) ??
        (map['isOfflineQueued'] as bool?) ??
        false;
    final String parsedDispatch = map['dispatch_status']?.toString() ??
        map['dispatchStatus']?.toString() ??
        map['lifecycleState']?.toString() ??
        (isQueued ? 'LOCALLY_QUEUED' : (map['status']?.toString() ?? 'AWAITING_DISPATCH'));
    final String parsedChannel = map['delivery_channel']?.toString() ??
        map['deliveryChannel']?.toString() ??
        (isQueued ? 'LOCAL_PENDING_SYNC' : 'ONLINE_PUSH_SMS');
    final bool parsedSmsAttempted = (map['sms_attempted_locally'] as bool?) ??
        (map['smsAttemptedLocally'] as bool?) ??
        false;
    final String parsedNotifStatus = map['notification_delivery_status']?.toString() ??
        map['notificationDeliveryStatus']?.toString() ??
        (isQueued ? 'QUEUED' : 'UNKNOWN');

    List<String> parsedHazards = [];
    if (map['hazards'] is List) {
      parsedHazards = (map['hazards'] as List).map((h) => h.toString()).toList();
    } else if (details?['hazards'] is List) {
      parsedHazards = (details!['hazards'] as List).map((h) => h.toString()).toList();
    }

    IncidentAiAnalysisData? parsedAi;
    if (map['aiAnalysis'] is Map) {
      parsedAi = IncidentAiAnalysisData.fromMap(Map<String, dynamic>.from(map['aiAnalysis'] as Map));
    } else if (map['ai_analysis_data'] != null && map['ai_analysis_data'].toString().isNotEmpty) {
      parsedAi = IncidentAiAnalysisData.fromJsonString(map['ai_analysis_data'].toString());
    }

    final canonicalId = docId ?? map['id']?.toString() ?? map['incidentId']?.toString() ?? '';
    final clientKey = map['client_incident_id']?.toString() ?? map['clientIncidentId']?.toString() ?? canonicalId;

    return IncidentReportModel(
      id: canonicalId,
      publicIncidentId: map['public_incident_id'] ?? map['publicIncidentId'] ?? canonicalId,
      clientIncidentId: clientKey,
      title: map['title'] ?? details?['title'] ?? 'Emergency Incident',
      incidentType: map['incident_type'] ?? map['incidentType'] ?? details?['incidentType'] ?? 'OTHER',
      description: map['description'] ?? details?['description'] ?? '',
      severity: map['severity'] ?? details?['severity'] ?? 'P2_HIGH',
      severityConfidence: (map['severity_confidence'] as num?)?.toDouble() ?? (map['severityConfidence'] as num?)?.toDouble(),
      status: map['status'] ?? map['lifecycleState'] ?? 'AWAITING_RESPONSE',
      source: map['source'] ?? details?['source'] ?? 'TEXT',
      locationName: map['location_name'] ?? map['locationName'] ?? location?['locationName'] ?? 'Disaster Sector',
      latitude: lat,
      longitude: lng,
      locationAccuracy: (map['location_accuracy'] as num?)?.toDouble() ??
          (map['locationAccuracy'] as num?)?.toDouble() ??
          (location?['accuracy'] as num?)?.toDouble() ??
          15.0,
      isLocationStale: parsedIsStale,
      hasLocation: parsedHasLocation,
      dispatchStatus: parsedDispatch,
      injuriesCount: (map['injuries_count'] as num?)?.toInt() ?? (details?['injuriesCount'] as num?)?.toInt(),
      trappedPeopleCount: (map['trapped_people_count'] as num?)?.toInt() ?? (details?['trappedPeopleCount'] as num?)?.toInt(),
      estimatedPeopleAffected: (map['estimated_people_affected'] as num?)?.toInt() ?? (details?['estimatedPeopleAffected'] as num?)?.toInt(),
      hazards: parsedHazards,
      additionalNotes: map['additional_notes']?.toString() ?? details?['additionalNotes']?.toString(),
      voiceTranscript: map['voice_transcript'] ?? map['voiceTranscript'],
      reportedByUserId: map['reported_by_user_id']?.toString() ?? map['reportedByUserId']?.toString(),
      reporterName: map['reporter_name'] ?? map['reporterName'] ?? 'Anonymous Citizen',
      mediaItems: parsedMedia,
      aiAnalysisStatus: map['ai_analysis_status'] ?? map['aiAnalysisStatus'] ?? (parsedAi != null ? 'COMPLETED' : 'PENDING'),
      aiAnalysis: parsedAi,
      reportedAt: map['reported_at'] != null
          ? DateTime.tryParse(map['reported_at'].toString()) ?? DateTime.now()
          : (map['reportedAt'] != null
              ? DateTime.tryParse(map['reportedAt'].toString()) ?? DateTime.now()
              : (details?['reportedAt'] != null ? DateTime.tryParse(details!['reportedAt'].toString()) ?? DateTime.now() : DateTime.now())),
      locationAcquiredAt: map['location_acquired_at'] != null
          ? DateTime.tryParse(map['location_acquired_at'].toString())
          : (map['locationAcquiredAt'] != null
              ? DateTime.tryParse(map['locationAcquiredAt'].toString())
              : (location?['acquiredAt'] != null ? DateTime.tryParse(location!['acquiredAt'].toString()) : null)),
      updatedAt: map['updated_at'] != null ? DateTime.tryParse(map['updated_at'].toString()) : null,
      isOfflineQueued: isQueued,
      deliveryChannel: parsedChannel,
      smsAttemptedLocally: parsedSmsAttempted,
      notificationDeliveryStatus: parsedNotifStatus,
      requiredServices: (map['requiredServices'] as List?)?.map((e) => e.toString()).toList() ??
          (map['required_services'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
      officialServices: (map['officialServices'] as List?)
              ?.whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList() ??
          const [],
      assignment: map['assignment'] is Map ? Map<String, dynamic>.from(map['assignment'] as Map) : null,
      channels: map['channels'] is Map ? Map<String, dynamic>.from(map['channels'] as Map) : null,
      lifecycleHistory: (map['lifecycleHistory'] as List?)
              ?.whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList() ??
          const [],
    );
  }

  IncidentReportModel copyWith({
    String? id,
    String? publicIncidentId,
    String? clientIncidentId,
    String? title,
    String? incidentType,
    String? description,
    String? severity,
    double? severityConfidence,
    String? status,
    String? source,
    String? locationName,
    double? latitude,
    double? longitude,
    double? locationAccuracy,
    bool? isLocationStale,
    bool? hasLocation,
    String? dispatchStatus,
    int? injuriesCount,
    int? trappedPeopleCount,
    int? estimatedPeopleAffected,
    List<String>? hazards,
    String? additionalNotes,
    String? voiceTranscript,
    String? reportedByUserId,
    String? reporterName,
    List<IncidentMediaItem>? mediaItems,
    String? aiAnalysisStatus,
    IncidentAiAnalysisData? aiAnalysis,
    DateTime? reportedAt,
    DateTime? locationAcquiredAt,
    DateTime? updatedAt,
    bool? isOfflineQueued,
    String? deliveryChannel,
    bool? smsAttemptedLocally,
    String? notificationDeliveryStatus,
    List<String>? requiredServices,
    List<Map<String, dynamic>>? officialServices,
    Map<String, dynamic>? assignment,
    Map<String, dynamic>? channels,
    List<Map<String, dynamic>>? lifecycleHistory,
  }) {
    return IncidentReportModel(
      id: id ?? this.id,
      publicIncidentId: publicIncidentId ?? this.publicIncidentId,
      clientIncidentId: clientIncidentId ?? this.clientIncidentId,
      title: title ?? this.title,
      incidentType: incidentType ?? this.incidentType,
      description: description ?? this.description,
      severity: severity ?? this.severity,
      severityConfidence: severityConfidence ?? this.severityConfidence,
      status: status ?? this.status,
      source: source ?? this.source,
      locationName: locationName ?? this.locationName,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      locationAccuracy: locationAccuracy ?? this.locationAccuracy,
      isLocationStale: isLocationStale ?? this.isLocationStale,
      hasLocation: hasLocation ?? this.hasLocation,
      dispatchStatus: dispatchStatus ?? this.dispatchStatus,
      injuriesCount: injuriesCount ?? this.injuriesCount,
      trappedPeopleCount: trappedPeopleCount ?? this.trappedPeopleCount,
      estimatedPeopleAffected: estimatedPeopleAffected ?? this.estimatedPeopleAffected,
      hazards: hazards ?? this.hazards,
      additionalNotes: additionalNotes ?? this.additionalNotes,
      voiceTranscript: voiceTranscript ?? this.voiceTranscript,
      reportedByUserId: reportedByUserId ?? this.reportedByUserId,
      reporterName: reporterName ?? this.reporterName,
      mediaItems: mediaItems ?? this.mediaItems,
      aiAnalysisStatus: aiAnalysisStatus ?? this.aiAnalysisStatus,
      aiAnalysis: aiAnalysis ?? this.aiAnalysis,
      reportedAt: reportedAt ?? this.reportedAt,
      locationAcquiredAt: locationAcquiredAt ?? this.locationAcquiredAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isOfflineQueued: isOfflineQueued ?? this.isOfflineQueued,
      deliveryChannel: deliveryChannel ?? this.deliveryChannel,
      smsAttemptedLocally: smsAttemptedLocally ?? this.smsAttemptedLocally,
      notificationDeliveryStatus: notificationDeliveryStatus ?? this.notificationDeliveryStatus,
      requiredServices: requiredServices ?? this.requiredServices,
      officialServices: officialServices ?? this.officialServices,
      assignment: assignment ?? this.assignment,
      channels: channels ?? this.channels,
      lifecycleHistory: lifecycleHistory ?? this.lifecycleHistory,
    );
  }
}
