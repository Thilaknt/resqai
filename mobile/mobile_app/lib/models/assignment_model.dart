import 'dart:math' as math;

class AssignmentModel {
  final String id;
  final String incidentId;
  final String? agencyId;
  final String? responderId;
  final String? volunteerId;
  final String? assignedBy;

  final String assignmentType; // PROFESSIONAL, VOLUNTEER
  final double matchScore;
  final double distanceKm;
  final double estimatedArrivalMinutes;

  final String status; // PENDING, OFFERED, ASSIGNED, ACCEPTED, DECLINED, EN_ROUTE, ARRIVED, RESPONDING, RESOLVED, COMPLETED, CANCELLED
  final String? notes;
  final String? declineReason;

  final DateTime assignedAt;
  final DateTime? acceptedAt;
  final DateTime? declinedAt;
  final DateTime? enRouteAt;
  final DateTime? arrivedAt;
  final DateTime? respondingAt;
  final DateTime? completedAt;

  // Contextual incident & responder metadata from SIH AssignmentResponse
  final String? incidentPublicId;
  final String? incidentTitle;
  final String? incidentType;
  final String? incidentSeverity;
  final String? incidentLocation;
  final double? incidentLatitude;
  final double? incidentLongitude;
  final String? incidentDescription;
  final String? aiTriageSummary;
  final List<String> hazardTags;
  final List<String> requiredResources;
  final String? reporterName;
  final String? reporterPhone;
  final String? responderName;
  final String? responderPhone;
  final String? agencyName;

  AssignmentModel({
    required this.id,
    required this.incidentId,
    this.agencyId,
    this.responderId,
    this.volunteerId,
    this.assignedBy,
    this.assignmentType = 'PROFESSIONAL',
    this.matchScore = 95.0,
    this.distanceKm = 0.0,
    this.estimatedArrivalMinutes = 5.0,
    this.status = 'ASSIGNED',
    this.notes,
    this.declineReason,
    required this.assignedAt,
    this.acceptedAt,
    this.declinedAt,
    this.enRouteAt,
    this.arrivedAt,
    this.respondingAt,
    this.completedAt,
    this.incidentPublicId,
    this.incidentTitle,
    this.incidentType,
    this.incidentSeverity,
    this.incidentLocation,
    this.incidentLatitude,
    this.incidentLongitude,
    this.incidentDescription,
    this.aiTriageSummary,
    this.hazardTags = const [],
    this.requiredResources = const [],
    this.reporterName,
    this.reporterPhone,
    this.responderName,
    this.responderPhone,
    this.agencyName,
  });

  /// Authoritative SIH state machine transitions
  static const Map<String, List<String>> validTransitions = {
    'ASSIGNED': ['ACCEPTED', 'DECLINED', 'CANCELLED'],
    'OFFERED': ['ACCEPTED', 'DECLINED', 'CANCELLED'],
    'PENDING': ['ACCEPTED', 'DECLINED', 'CANCELLED'],
    'ACCEPTED': ['EN_ROUTE', 'DECLINED', 'CANCELLED'],
    'EN_ROUTE': ['ARRIVED', 'CANCELLED'],
    'ARRIVED': ['RESPONDING', 'CANCELLED'],
    'RESPONDING': ['RESOLVED', 'COMPLETED', 'CANCELLED'],
    'RESOLVED': [],
    'COMPLETED': [],
    'DECLINED': [],
    'CANCELLED': [],
  };

  /// Verify if transitioning to [targetStatus] is valid under SIH rules
  bool canTransitionTo(String targetStatus) {
    final allowed = validTransitions[status.toUpperCase()] ?? [];
    return allowed.contains(targetStatus.toUpperCase());
  }

  /// List of valid next statuses for the current lifecycle state
  List<String> get validNextStatuses => validTransitions[status.toUpperCase()] ?? [];

  bool get isAssigned => status == 'ASSIGNED' || status == 'OFFERED' || status == 'PENDING';
  bool get isAccepted => status == 'ACCEPTED';
  bool get isEnRoute => status == 'EN_ROUTE';
  bool get isArrived => status == 'ARRIVED';
  bool get hasArrived => isArrived;
  bool get isResponding => status == 'RESPONDING';
  bool get isResolved => status == 'RESOLVED' || status == 'COMPLETED';
  bool get isFinished => isResolved;
  bool get isDeclined => status == 'DECLINED';
  bool get isCancelled => status == 'CANCELLED';

  /// Calculate Haversine distance in km from responder location to incident
  double distanceFrom(double currentLat, double currentLng) {
    if (incidentLatitude == null || incidentLongitude == null) return distanceKm;
    const double r = 6371.0;
    final dLat = (incidentLatitude! - currentLat) * (math.pi / 180.0);
    final dLng = (incidentLongitude! - currentLng) * (math.pi / 180.0);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(currentLat * (math.pi / 180.0)) *
            math.cos(incidentLatitude! * (math.pi / 180.0)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return math.max(0.1, double.parse((r * c).toStringAsFixed(1)));
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'incident_id': incidentId,
      'agency_id': agencyId,
      'responder_id': responderId,
      'volunteer_id': volunteerId,
      'assigned_by': assignedBy,
      'assignment_type': assignmentType,
      'match_score': matchScore,
      'distance_km': distanceKm,
      'estimated_arrival_minutes': estimatedArrivalMinutes,
      'status': status,
      'notes': notes,
      'decline_reason': declineReason,
      'assigned_at': assignedAt.toIso8601String(),
      'accepted_at': acceptedAt?.toIso8601String(),
      'declined_at': declinedAt?.toIso8601String(),
      'en_route_at': enRouteAt?.toIso8601String(),
      'arrived_at': arrivedAt?.toIso8601String(),
      'responding_at': respondingAt?.toIso8601String(),
      'completed_at': completedAt?.toIso8601String(),
      'incident_public_id': incidentPublicId,
      'incident_title': incidentTitle,
      'incident_type': incidentType,
      'incident_severity': incidentSeverity,
      'incident_location': incidentLocation,
      'incident_latitude': incidentLatitude,
      'incident_longitude': incidentLongitude,
      'incident_description': incidentDescription,
      'ai_triage_summary': aiTriageSummary,
      'hazard_tags': hazardTags,
      'required_resources': requiredResources,
      'reporter_name': reporterName,
      'reporter_phone': reporterPhone,
      'responder_name': responderName,
      'responder_phone': responderPhone,
      'agency_name': agencyName,
    };
  }

  factory AssignmentModel.fromMap(Map<String, dynamic> map, [String? docId]) {
    double? incLat;
    double? incLng;
    if (map['incident_latitude'] != null) {
      incLat = (map['incident_latitude'] as num?)?.toDouble();
    } else if (map['incident_lat'] != null) {
      incLat = (map['incident_lat'] as num?)?.toDouble();
    } else if (map['incident'] is Map && map['incident']['latitude'] != null) {
      incLat = (map['incident']['latitude'] as num?)?.toDouble();
    }

    if (map['incident_longitude'] != null) {
      incLng = (map['incident_longitude'] as num?)?.toDouble();
    } else if (map['incident_lng'] != null) {
      incLng = (map['incident_lng'] as num?)?.toDouble();
    } else if (map['incident'] is Map && map['incident']['longitude'] != null) {
      incLng = (map['incident']['longitude'] as num?)?.toDouble();
    }

    return AssignmentModel(
      id: docId ?? map['id']?.toString() ?? '',
      incidentId: map['incident_id']?.toString() ?? map['incidentId']?.toString() ?? '',
      agencyId: map['agency_id']?.toString() ?? map['agencyId']?.toString(),
      responderId: map['responder_id']?.toString() ?? map['responderId']?.toString(),
      volunteerId: map['volunteer_id']?.toString() ?? map['volunteerId']?.toString(),
      assignedBy: map['assigned_by']?.toString() ?? map['assignedBy']?.toString(),
      assignmentType: map['assignment_type'] ?? map['assignmentType'] ?? 'PROFESSIONAL',
      matchScore: (map['match_score'] as num?)?.toDouble() ?? 95.0,
      distanceKm: (map['distance_km'] as num?)?.toDouble() ?? 0.0,
      estimatedArrivalMinutes: (map['estimated_arrival_minutes'] as num?)?.toDouble() ?? 5.0,
      status: (map['status']?.toString() ?? 'ASSIGNED').toUpperCase(),
      notes: map['notes']?.toString(),
      declineReason: map['decline_reason']?.toString() ?? map['declineReason']?.toString(),
      assignedAt: map['assigned_at'] != null 
          ? DateTime.tryParse(map['assigned_at'].toString()) ?? DateTime.now() 
          : DateTime.now(),
      acceptedAt: map['accepted_at'] != null ? DateTime.tryParse(map['accepted_at'].toString()) : null,
      declinedAt: map['declined_at'] != null ? DateTime.tryParse(map['declined_at'].toString()) : null,
      enRouteAt: map['en_route_at'] != null ? DateTime.tryParse(map['en_route_at'].toString()) : null,
      arrivedAt: map['arrived_at'] != null ? DateTime.tryParse(map['arrived_at'].toString()) : null,
      respondingAt: map['responding_at'] != null ? DateTime.tryParse(map['responding_at'].toString()) : null,
      completedAt: map['completed_at'] != null ? DateTime.tryParse(map['completed_at'].toString()) : null,
      incidentPublicId: map['incident_public_id']?.toString() ?? map['public_incident_id']?.toString(),
      incidentTitle: map['incident_title']?.toString() ?? map['title']?.toString(),
      incidentType: map['incident_type']?.toString(),
      incidentSeverity: map['incident_severity']?.toString() ?? map['severity']?.toString(),
      incidentLocation: map['incident_location']?.toString() ?? map['location_name']?.toString(),
      incidentLatitude: incLat,
      incidentLongitude: incLng,
      incidentDescription: map['incident_description']?.toString() ?? map['description']?.toString(),
      aiTriageSummary: map['ai_triage_summary']?.toString(),
      hazardTags: (map['hazard_tags'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      requiredResources: (map['required_resources'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      reporterName: map['reporter_name']?.toString(),
      reporterPhone: map['reporter_phone']?.toString(),
      responderName: map['responder_name']?.toString(),
      responderPhone: map['responder_phone']?.toString(),
      agencyName: map['agency_name']?.toString(),
    );
  }

  AssignmentModel copyWith({
    String? id,
    String? incidentId,
    String? agencyId,
    String? responderId,
    String? volunteerId,
    String? assignedBy,
    String? assignmentType,
    double? matchScore,
    double? distanceKm,
    double? estimatedArrivalMinutes,
    String? status,
    String? notes,
    String? declineReason,
    DateTime? assignedAt,
    DateTime? acceptedAt,
    DateTime? declinedAt,
    DateTime? enRouteAt,
    DateTime? arrivedAt,
    DateTime? respondingAt,
    DateTime? completedAt,
    String? incidentPublicId,
    String? incidentTitle,
    String? incidentType,
    String? incidentSeverity,
    String? incidentLocation,
    double? incidentLatitude,
    double? incidentLongitude,
    String? incidentDescription,
    String? aiTriageSummary,
    List<String>? hazardTags,
    List<String>? requiredResources,
    String? reporterName,
    String? reporterPhone,
    String? responderName,
    String? responderPhone,
    String? agencyName,
  }) {
    return AssignmentModel(
      id: id ?? this.id,
      incidentId: incidentId ?? this.incidentId,
      agencyId: agencyId ?? this.agencyId,
      responderId: responderId ?? this.responderId,
      volunteerId: volunteerId ?? this.volunteerId,
      assignedBy: assignedBy ?? this.assignedBy,
      assignmentType: assignmentType ?? this.assignmentType,
      matchScore: matchScore ?? this.matchScore,
      distanceKm: distanceKm ?? this.distanceKm,
      estimatedArrivalMinutes: estimatedArrivalMinutes ?? this.estimatedArrivalMinutes,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      declineReason: declineReason ?? this.declineReason,
      assignedAt: assignedAt ?? this.assignedAt,
      acceptedAt: acceptedAt ?? this.acceptedAt,
      declinedAt: declinedAt ?? this.declinedAt,
      enRouteAt: enRouteAt ?? this.enRouteAt,
      arrivedAt: arrivedAt ?? this.arrivedAt,
      respondingAt: respondingAt ?? this.respondingAt,
      completedAt: completedAt ?? this.completedAt,
      incidentPublicId: incidentPublicId ?? this.incidentPublicId,
      incidentTitle: incidentTitle ?? this.incidentTitle,
      incidentType: incidentType ?? this.incidentType,
      incidentSeverity: incidentSeverity ?? this.incidentSeverity,
      incidentLocation: incidentLocation ?? this.incidentLocation,
      incidentLatitude: incidentLatitude ?? this.incidentLatitude,
      incidentLongitude: incidentLongitude ?? this.incidentLongitude,
      incidentDescription: incidentDescription ?? this.incidentDescription,
      aiTriageSummary: aiTriageSummary ?? this.aiTriageSummary,
      hazardTags: hazardTags ?? this.hazardTags,
      requiredResources: requiredResources ?? this.requiredResources,
      reporterName: reporterName ?? this.reporterName,
      reporterPhone: reporterPhone ?? this.reporterPhone,
      responderName: responderName ?? this.responderName,
      responderPhone: responderPhone ?? this.responderPhone,
      agencyName: agencyName ?? this.agencyName,
    );
  }
}
