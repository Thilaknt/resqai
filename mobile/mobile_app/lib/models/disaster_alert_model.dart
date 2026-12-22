class DisasterAlertModel {
  final String id;
  final String title;
  final String message;
  final String alertType; // FLOOD_WARNING, FIRE_WARNING, LANDSLIDE_WARNING, CYCLONE_WARNING, EARTHQUAKE_WARNING, GENERAL_EMERGENCY, PREPAREDNESS_NOTICE
  final String severity; // INFO, ADVISORY, WARNING, CRITICAL
  final String targetScope; // GLOBAL, RISK_ZONE, AREA
  final String? riskZoneId;
  final String? riskZoneName;
  final double? targetLatitude;
  final double? targetLongitude;
  final double? targetRadiusKm;
  final String status; // DRAFT, ACTIVE, EXPIRED, CANCELLED
  final bool isExternalCap;
  final String? capIdentifier;
  final String? sender;
  final String? instruction;
  final String? areaDesc;
  final DateTime? issuedAt;
  final DateTime? expiresAt;
  final DateTime createdAt;

  DisasterAlertModel({
    required this.id,
    required this.title,
    required this.message,
    this.alertType = 'GENERAL_EMERGENCY',
    this.severity = 'ADVISORY',
    this.targetScope = 'GLOBAL',
    this.riskZoneId,
    this.riskZoneName,
    this.targetLatitude,
    this.targetLongitude,
    this.targetRadiusKm,
    this.status = 'ACTIVE',
    this.isExternalCap = false,
    this.capIdentifier,
    this.sender,
    this.instruction,
    this.areaDesc,
    this.issuedAt,
    this.expiresAt,
    required this.createdAt,
  });

  bool get isCritical => severity == 'CRITICAL';
  bool get isWarning => severity == 'WARNING';
  bool get isExpired => (expiresAt != null && expiresAt!.isBefore(DateTime.now())) || status.toUpperCase() == 'EXPIRED';
  bool get isActive {
    final st = status.toUpperCase();
    return (st == 'ACTIVE' || st == 'ACTUAL') && !isExpired;
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'message': message,
      'alert_type': alertType,
      'severity': severity,
      'target_scope': targetScope,
      'risk_zone_id': riskZoneId,
      'risk_zone_name': riskZoneName,
      'target_latitude': targetLatitude,
      'target_longitude': targetLongitude,
      'target_radius_km': targetRadiusKm,
      'status': status,
      'is_external_cap': isExternalCap,
      'cap_identifier': capIdentifier,
      'sender': sender,
      'instruction': instruction,
      'area_desc': areaDesc,
      'issued_at': issuedAt?.toIso8601String(),
      'expires_at': expiresAt?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory DisasterAlertModel.fromMap(Map<String, dynamic> map, [String? docId]) {
    final capId = map['cap_identifier'] ?? map['identifier'];
    final isCap = map['is_external_cap'] == true || capId != null;

    DateTime? parseDate(dynamic val) {
      if (val == null) return null;
      return DateTime.tryParse(val.toString());
    }

    final issued = parseDate(map['issued_at']) ?? 
                   parseDate(map['sent']) ?? 
                   parseDate(map['effective']);
    final expires = parseDate(map['expires_at']) ?? 
                    parseDate(map['expires']);

    return DisasterAlertModel(
      id: docId ?? map['id']?.toString() ?? capId?.toString() ?? '',
      title: map['title'] ?? map['headline'] ?? '',
      message: map['message'] ?? map['description'] ?? '',
      alertType: map['alert_type'] ?? map['event'] ?? 'GENERAL_EMERGENCY',
      severity: map['severity']?.toString().toUpperCase() ?? 'ADVISORY',
      targetScope: map['target_scope'] ?? 'GLOBAL',
      riskZoneId: map['risk_zone_id']?.toString(),
      riskZoneName: map['risk_zone_name'],
      targetLatitude: (map['target_latitude'] as num?)?.toDouble() ?? (map['latitude'] as num?)?.toDouble(),
      targetLongitude: (map['target_longitude'] as num?)?.toDouble() ?? (map['longitude'] as num?)?.toDouble(),
      targetRadiusKm: (map['target_radius_km'] as num?)?.toDouble(),
      status: map['status'] ?? 'ACTIVE',
      isExternalCap: isCap,
      capIdentifier: capId?.toString(),
      sender: map['sender'] ?? map['source'] ?? (isCap ? 'SACHET / NDMA CAP v1.2' : 'ResQ AI Command Center'),
      instruction: map['instruction']?.toString(),
      areaDesc: map['area_desc'] ?? map['areaDesc'] ?? map['risk_zone_name'],
      issuedAt: issued,
      expiresAt: expires,
      createdAt: map['created_at'] != null 
          ? DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now() 
          : DateTime.now(),
    );
  }

  DisasterAlertModel copyWith({
    String? id,
    String? title,
    String? message,
    String? alertType,
    String? severity,
    String? targetScope,
    String? riskZoneId,
    String? riskZoneName,
    double? targetLatitude,
    double? targetLongitude,
    double? targetRadiusKm,
    String? status,
    bool? isExternalCap,
    String? capIdentifier,
    String? sender,
    String? instruction,
    String? areaDesc,
    DateTime? issuedAt,
    DateTime? expiresAt,
    DateTime? createdAt,
  }) {
    return DisasterAlertModel(
      id: id ?? this.id,
      title: title ?? this.title,
      message: message ?? this.message,
      alertType: alertType ?? this.alertType,
      severity: severity ?? this.severity,
      targetScope: targetScope ?? this.targetScope,
      riskZoneId: riskZoneId ?? this.riskZoneId,
      riskZoneName: riskZoneName ?? this.riskZoneName,
      targetLatitude: targetLatitude ?? this.targetLatitude,
      targetLongitude: targetLongitude ?? this.targetLongitude,
      targetRadiusKm: targetRadiusKm ?? this.targetRadiusKm,
      status: status ?? this.status,
      isExternalCap: isExternalCap ?? this.isExternalCap,
      capIdentifier: capIdentifier ?? this.capIdentifier,
      sender: sender ?? this.sender,
      instruction: instruction ?? this.instruction,
      areaDesc: areaDesc ?? this.areaDesc,
      issuedAt: issuedAt ?? this.issuedAt,
      expiresAt: expiresAt ?? this.expiresAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
