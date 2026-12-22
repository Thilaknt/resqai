class RecoveryTaskModel {
  final String id;
  final String? incidentId;
  final String? damageAssessmentId;
  final String title;
  final String? description;
  final String taskType; // ROAD_REPAIR, BUILDING_REPAIR, POWER_RESTORATION, WATER_RESTORATION, DEBRIS_CLEARANCE, INFRASTRUCTURE_REPAIR, OTHER
  final String? responsibleAgencyId;
  final String? responsibleAgencyName;
  final String? assignedTo;
  final String priority; // LOW, MEDIUM, HIGH, CRITICAL
  final String status; // PLANNED, ASSIGNED, IN_PROGRESS, BLOCKED, COMPLETED, CANCELLED
  final int progressPercent; // 0 to 100
  final DateTime? targetDate;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final String? notes;
  final DateTime createdAt;

  RecoveryTaskModel({
    required this.id,
    this.incidentId,
    this.damageAssessmentId,
    required this.title,
    this.description,
    this.taskType = 'INFRASTRUCTURE_REPAIR',
    this.responsibleAgencyId,
    this.responsibleAgencyName,
    this.assignedTo,
    this.priority = 'MEDIUM',
    this.status = 'PLANNED',
    this.progressPercent = 0,
    this.targetDate,
    this.startedAt,
    this.completedAt,
    this.notes,
    required this.createdAt,
  });

  bool get isCompleted => status == 'COMPLETED' || progressPercent >= 100;
  bool get isBlocked => status == 'BLOCKED';
  bool get isInProgress => status == 'IN_PROGRESS';

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'incident_id': incidentId,
      'damage_assessment_id': damageAssessmentId,
      'title': title,
      'description': description,
      'task_type': taskType,
      'responsible_agency_id': responsibleAgencyId,
      'responsible_agency_name': responsibleAgencyName,
      'assigned_to': assignedTo,
      'priority': priority,
      'status': status,
      'progress_percent': progressPercent,
      'target_date': targetDate?.toIso8601String(),
      'started_at': startedAt?.toIso8601String(),
      'completed_at': completedAt?.toIso8601String(),
      'notes': notes,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory RecoveryTaskModel.fromMap(Map<String, dynamic> map, [String? docId]) {
    return RecoveryTaskModel(
      id: docId ?? map['id']?.toString() ?? '',
      incidentId: map['incident_id']?.toString() ?? map['incidentId']?.toString(),
      damageAssessmentId: map['damage_assessment_id']?.toString() ?? map['damageAssessmentId']?.toString(),
      title: map['title'] ?? 'Recovery Task',
      description: map['description'],
      taskType: map['task_type'] ?? map['taskType'] ?? 'INFRASTRUCTURE_REPAIR',
      responsibleAgencyId: map['responsible_agency_id']?.toString() ?? map['responsibleAgencyId']?.toString(),
      responsibleAgencyName: map['responsible_agency_name'] ?? map['responsibleAgencyName'],
      assignedTo: map['assigned_to']?.toString() ?? map['assignedTo']?.toString(),
      priority: map['priority'] ?? 'MEDIUM',
      status: map['status'] ?? 'PLANNED',
      progressPercent: (map['progress_percent'] as num?)?.toInt() ?? (map['progressPercent'] as num?)?.toInt() ?? 0,
      targetDate: map['target_date'] != null ? DateTime.tryParse(map['target_date'].toString()) : null,
      startedAt: map['started_at'] != null ? DateTime.tryParse(map['started_at'].toString()) : null,
      completedAt: map['completed_at'] != null ? DateTime.tryParse(map['completed_at'].toString()) : null,
      notes: map['notes'],
      createdAt: map['created_at'] != null 
          ? DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now() 
          : DateTime.now(),
    );
  }
}
