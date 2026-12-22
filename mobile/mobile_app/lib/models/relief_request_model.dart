class ReliefRequestModel {
  final String id;
  final String? incidentId;
  final String? damageAssessmentId;
  final String? shelterId;
  final String? resourceId;
  final String? requesterId;
  final String? requestingAgencyId;
  
  final String location;
  final String reliefType; // FOOD, WATER, MEDICAL, SHELTER, CLOTHING, BLANKETS, HYGIENE, POWER, COMMUNICATION, TRANSPORT, OTHER
  final String itemName;
  
  // Mathematical Integrity: distributed <= allocated <= requested
  final int quantityRequested;
  final int quantityAllocated;
  final int quantityDistributed;
  final String unit;
  
  final String priority; // LOW, MEDIUM, HIGH, CRITICAL
  final String status; // REQUESTED, APPROVED, ALLOCATED, IN_DISTRIBUTION, DISTRIBUTED, FULFILLED, REJECTED, CANCELLED
  final String? notes;
  
  final DateTime requestedAt;
  final DateTime? allocatedAt;
  final DateTime? distributedAt;
  final DateTime createdAt;

  ReliefRequestModel({
    required this.id,
    this.incidentId,
    this.damageAssessmentId,
    this.shelterId,
    this.resourceId,
    this.requesterId,
    this.requestingAgencyId,
    required this.location,
    this.reliefType = 'FOOD',
    required this.itemName,
    required this.quantityRequested,
    this.quantityAllocated = 0,
    this.quantityDistributed = 0,
    this.unit = 'units',
    this.priority = 'MEDIUM',
    this.status = 'REQUESTED',
    this.notes,
    required this.requestedAt,
    this.allocatedAt,
    this.distributedAt,
    required this.createdAt,
  });

  int get remainingToAllocate => (quantityRequested - quantityAllocated).clamp(0, quantityRequested);
  int get remainingToDistribute => (quantityAllocated - quantityDistributed).clamp(0, quantityAllocated);
  double get fulfillmentRate => quantityRequested > 0 ? (quantityDistributed / quantityRequested).clamp(0.0, 1.0) : 0.0;
  bool get isFulfilled => status == 'FULFILLED' || (quantityDistributed >= quantityRequested && quantityRequested > 0);

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'incident_id': incidentId,
      'damage_assessment_id': damageAssessmentId,
      'shelter_id': shelterId,
      'resource_id': resourceId,
      'requester_id': requesterId,
      'requesting_agency_id': requestingAgencyId,
      'location': location,
      'relief_type': reliefType,
      'item_name': itemName,
      'quantity_requested': quantityRequested,
      'quantity_allocated': quantityAllocated,
      'quantity_distributed': quantityDistributed,
      'unit': unit,
      'priority': priority,
      'status': status,
      'notes': notes,
      'requested_at': requestedAt.toIso8601String(),
      'allocated_at': allocatedAt?.toIso8601String(),
      'distributed_at': distributedAt?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory ReliefRequestModel.fromMap(Map<String, dynamic> map, [String? docId]) {
    return ReliefRequestModel(
      id: docId ?? map['id']?.toString() ?? '',
      incidentId: map['incident_id']?.toString() ?? map['incidentId']?.toString(),
      damageAssessmentId: map['damage_assessment_id']?.toString() ?? map['damageAssessmentId']?.toString(),
      shelterId: map['shelter_id']?.toString() ?? map['shelterId']?.toString(),
      resourceId: map['resource_id']?.toString() ?? map['resourceId']?.toString(),
      requesterId: map['requester_id']?.toString() ?? map['requesterId']?.toString(),
      requestingAgencyId: map['requesting_agency_id']?.toString() ?? map['requestingAgencyId']?.toString(),
      location: map['location'] ?? 'Disaster Sector',
      reliefType: map['relief_type'] ?? map['reliefType'] ?? 'FOOD',
      itemName: map['item_name'] ?? map['itemName'] ?? '',
      quantityRequested: (map['quantity_requested'] as num?)?.toInt() ?? (map['quantityRequested'] as num?)?.toInt() ?? 1,
      quantityAllocated: (map['quantity_allocated'] as num?)?.toInt() ?? (map['quantityAllocated'] as num?)?.toInt() ?? 0,
      quantityDistributed: (map['quantity_distributed'] as num?)?.toInt() ?? (map['quantityDistributed'] as num?)?.toInt() ?? 0,
      unit: map['unit'] ?? 'units',
      priority: map['priority'] ?? 'MEDIUM',
      status: map['status'] ?? 'REQUESTED',
      notes: map['notes'],
      requestedAt: map['requested_at'] != null 
          ? DateTime.tryParse(map['requested_at'].toString()) ?? DateTime.now() 
          : DateTime.now(),
      allocatedAt: map['allocated_at'] != null ? DateTime.tryParse(map['allocated_at'].toString()) : null,
      distributedAt: map['distributed_at'] != null ? DateTime.tryParse(map['distributed_at'].toString()) : null,
      createdAt: map['created_at'] != null 
          ? DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now() 
          : DateTime.now(),
    );
  }
}
