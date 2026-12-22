class DamageAssessmentModel {
  final String id;
  final String incidentId;
  final String? assessedBy;
  final String assessmentStatus; // DRAFT, IN_REVIEW, VERIFIED, CLOSED
  final String estimatedDamageLevel; // LOW, MODERATE, HIGH, SEVERE, CATASTROPHIC
  
  // Quantifiable Impact Counts
  final int peopleAffected;
  final int peopleEvacuated;
  final int peopleInjured;
  final int fatalities;
  final int buildingsDamaged;
  final int roadsDamaged;
  final int vehiclesDamaged;
  final int infrastructureDamaged;
  
  // AI Assistance vs Human Verification
  final String? aiClassification;
  final String? aiSummary;
  final String? aiConfidence;
  final bool isAiAssisted;
  final bool isHumanVerified;
  final String? verifiedBy;
  final DateTime? verifiedAt;
  
  final String? summary;
  final DateTime createdAt;
  final DateTime? updatedAt;

  DamageAssessmentModel({
    required this.id,
    required this.incidentId,
    this.assessedBy,
    this.assessmentStatus = 'DRAFT',
    this.estimatedDamageLevel = 'MODERATE',
    this.peopleAffected = 0,
    this.peopleEvacuated = 0,
    this.peopleInjured = 0,
    this.fatalities = 0,
    this.buildingsDamaged = 0,
    this.roadsDamaged = 0,
    this.vehiclesDamaged = 0,
    this.infrastructureDamaged = 0,
    this.aiClassification,
    this.aiSummary,
    this.aiConfidence,
    this.isAiAssisted = true,
    this.isHumanVerified = false,
    this.verifiedBy,
    this.verifiedAt,
    this.summary,
    required this.createdAt,
    this.updatedAt,
  });

  bool get isVerified => isHumanVerified || assessmentStatus == 'VERIFIED';
  bool get isSevere => estimatedDamageLevel == 'SEVERE' || estimatedDamageLevel == 'CATASTROPHIC';

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'incident_id': incidentId,
      'assessed_by': assessedBy,
      'assessment_status': assessmentStatus,
      'estimated_damage_level': estimatedDamageLevel,
      'people_affected': peopleAffected,
      'people_evacuated': peopleEvacuated,
      'people_injured': peopleInjured,
      'fatalities': fatalities,
      'buildings_damaged': buildingsDamaged,
      'roads_damaged': roadsDamaged,
      'vehicles_damaged': vehiclesDamaged,
      'infrastructure_damaged': infrastructureDamaged,
      'ai_classification': aiClassification,
      'ai_summary': aiSummary,
      'ai_confidence': aiConfidence,
      'is_ai_assisted': isAiAssisted,
      'is_human_verified': isHumanVerified,
      'verified_by': verifiedBy,
      'verified_at': verifiedAt?.toIso8601String(),
      'summary': summary,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
    };
  }

  factory DamageAssessmentModel.fromMap(Map<String, dynamic> map, [String? docId]) {
    return DamageAssessmentModel(
      id: docId ?? map['id']?.toString() ?? '',
      incidentId: map['incident_id']?.toString() ?? map['incidentId']?.toString() ?? '',
      assessedBy: map['assessed_by']?.toString() ?? map['assessedBy']?.toString(),
      assessmentStatus: map['assessment_status'] ?? map['assessmentStatus'] ?? 'DRAFT',
      estimatedDamageLevel: map['estimated_damage_level'] ?? map['estimatedDamageLevel'] ?? 'MODERATE',
      peopleAffected: (map['people_affected'] as num?)?.toInt() ?? (map['peopleAffected'] as num?)?.toInt() ?? 0,
      peopleEvacuated: (map['people_evacuated'] as num?)?.toInt() ?? (map['peopleEvacuated'] as num?)?.toInt() ?? 0,
      peopleInjured: (map['people_injured'] as num?)?.toInt() ?? (map['peopleInjured'] as num?)?.toInt() ?? 0,
      fatalities: (map['fatalities'] as num?)?.toInt() ?? 0,
      buildingsDamaged: (map['buildings_damaged'] as num?)?.toInt() ?? (map['buildingsDamaged'] as num?)?.toInt() ?? 0,
      roadsDamaged: (map['roads_damaged'] as num?)?.toInt() ?? (map['roadsDamaged'] as num?)?.toInt() ?? 0,
      vehiclesDamaged: (map['vehicles_damaged'] as num?)?.toInt() ?? (map['vehiclesDamaged'] as num?)?.toInt() ?? 0,
      infrastructureDamaged: (map['infrastructure_damaged'] as num?)?.toInt() ?? (map['infrastructureDamaged'] as num?)?.toInt() ?? 0,
      aiClassification: map['ai_classification'] ?? map['aiClassification'],
      aiSummary: map['ai_summary'] ?? map['aiSummary'],
      aiConfidence: map['ai_confidence']?.toString() ?? map['aiConfidence']?.toString(),
      isAiAssisted: map['is_ai_assisted'] ?? map['isAiAssisted'] ?? true,
      isHumanVerified: map['is_human_verified'] ?? map['isHumanVerified'] ?? false,
      verifiedBy: map['verified_by']?.toString() ?? map['verifiedBy']?.toString(),
      verifiedAt: map['verified_at'] != null ? DateTime.tryParse(map['verified_at'].toString()) : null,
      summary: map['summary'],
      createdAt: map['created_at'] != null 
          ? DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: map['updated_at'] != null ? DateTime.tryParse(map['updated_at'].toString()) : null,
    );
  }
}
