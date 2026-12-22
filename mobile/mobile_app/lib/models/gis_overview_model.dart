import '../models/risk_zone_model.dart';
import '../models/shelter_model.dart';

/// Authoritative Admin Command Center node
class AdminNode {
  final String id;
  final String name;
  final String role;
  final String locationName;
  final double latitude;
  final double longitude;
  final String phone;

  const AdminNode({
    required this.id,
    required this.name,
    required this.role,
    required this.locationName,
    required this.latitude,
    required this.longitude,
    required this.phone,
  });

  factory AdminNode.fromMap(Map<String, dynamic> map) {
    return AdminNode(
      id: map['id']?.toString() ?? 'admin-hiriyur',
      name: map['name']?.toString() ?? 'Admin Command Center',
      role: map['role']?.toString() ?? 'ADMIN',
      locationName: map['location_name']?.toString() ?? 'Hiriyur, Karnataka',
      latitude: (map['latitude'] as num?)?.toDouble() ?? 13.9454,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 76.6186,
      phone: map['phone']?.toString() ?? '7892300541',
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'role': role,
    'location_name': locationName,
    'latitude': latitude,
    'longitude': longitude,
    'phone': phone,
  };
}

/// Predefined Emergency Service Node
class EmergencyServiceNode {
  final String id;
  final String registrationId;
  final String name;
  final String type;
  final String contactPhone;
  final double latitude;
  final double longitude;
  final String operatingRegion;
  final double distanceToAdminKm;
  final List<String> capabilities;

  const EmergencyServiceNode({
    required this.id,
    required this.registrationId,
    required this.name,
    required this.type,
    required this.contactPhone,
    required this.latitude,
    required this.longitude,
    required this.operatingRegion,
    required this.distanceToAdminKm,
    required this.capabilities,
  });

  factory EmergencyServiceNode.fromMap(Map<String, dynamic> map) {
    return EmergencyServiceNode(
      id: map['id']?.toString() ?? '',
      registrationId: map['registration_id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'Emergency Service',
      type: map['type']?.toString() ?? 'General Emergency',
      contactPhone: map['contact_phone']?.toString() ?? '',
      latitude: (map['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 0.0,
      operatingRegion: map['operating_region']?.toString() ?? '',
      distanceToAdminKm: (map['distance_to_admin_km'] as num?)?.toDouble() ?? 0.0,
      capabilities: (map['capabilities'] as List<dynamic>?)
              ?.map((c) => c.toString())
              .toList() ??
          [],
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'registration_id': registrationId,
    'name': name,
    'type': type,
    'contact_phone': contactPhone,
    'latitude': latitude,
    'longitude': longitude,
    'operating_region': operatingRegion,
    'distance_to_admin_km': distanceToAdminKm,
    'capabilities': capabilities,
  };
}

/// Designated Responder Node
class ResponderNode {
  final String id;
  final String name;
  final String role;
  final String designation;
  final String? agencyId;
  final String agencyName;
  final String phone;
  final double latitude;
  final double longitude;
  final double operatingRadiusKm;
  final String availabilityStatus;
  final double distanceToAdminKm;
  final List<String> capabilities;

  const ResponderNode({
    required this.id,
    required this.name,
    required this.role,
    required this.designation,
    this.agencyId,
    required this.agencyName,
    required this.phone,
    required this.latitude,
    required this.longitude,
    required this.operatingRadiusKm,
    required this.availabilityStatus,
    required this.distanceToAdminKm,
    required this.capabilities,
  });

  factory ResponderNode.fromMap(Map<String, dynamic> map) {
    return ResponderNode(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'Responder',
      role: map['role']?.toString() ?? 'Field Responder',
      designation: map['designation']?.toString() ?? 'Specialist',
      agencyId: map['agency_id']?.toString(),
      agencyName: map['agency_name']?.toString() ?? 'Emergency Services Command',
      phone: map['phone']?.toString() ?? '',
      latitude: (map['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 0.0,
      operatingRadiusKm: (map['operating_radius_km'] as num?)?.toDouble() ?? 5.0,
      availabilityStatus: map['availability_status']?.toString() ?? 'AVAILABLE',
      distanceToAdminKm: (map['distance_to_admin_km'] as num?)?.toDouble() ?? 0.0,
      capabilities: (map['capabilities'] as List<dynamic>?)
              ?.map((c) => c.toString())
              .toList() ??
          [],
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'role': role,
    'designation': designation,
    'agency_id': agencyId,
    'agency_name': agencyName,
    'phone': phone,
    'latitude': latitude,
    'longitude': longitude,
    'operating_radius_km': operatingRadiusKm,
    'availability_status': availabilityStatus,
    'distance_to_admin_km': distanceToAdminKm,
    'capabilities': capabilities,
  };
}

/// Comprehensive Authoritative GIS Overview Model
class GisOverviewModel {
  final AdminNode admin;
  final Map<String, dynamic> reference;
  final List<EmergencyServiceNode> services;
  final List<ResponderNode> responders;
  final List<RiskZoneModel> riskZones;
  final List<ShelterModel> shelters;

  const GisOverviewModel({
    required this.admin,
    required this.reference,
    required this.services,
    required this.responders,
    required this.riskZones,
    required this.shelters,
  });

  factory GisOverviewModel.fromMap(Map<String, dynamic> map) {
    final adminRaw = map['admin'] ?? map['admin_node'];
    return GisOverviewModel(
      admin: adminRaw != null
          ? AdminNode.fromMap(adminRaw as Map<String, dynamic>)
          : defaultAdmin,
      reference: map['reference'] as Map<String, dynamic>? ?? {
        'name': 'Tiptur, Karnataka',
        'latitude': 13.2555,
        'longitude': 76.4777,
      },
      services: (map['services'] as List<dynamic>?)
              ?.map((s) => EmergencyServiceNode.fromMap(s as Map<String, dynamic>))
              .toList() ??
          defaultServices,
      responders: (map['responders'] as List<dynamic>?)
              ?.map((r) => ResponderNode.fromMap(r as Map<String, dynamic>))
              .toList() ??
          defaultResponders,
      riskZones: (map['risk_zones'] as List<dynamic>?)
              ?.map((z) => RiskZoneModel.fromMap(z as Map<String, dynamic>))
              .toList() ??
          [],
      shelters: (map['shelters'] as List<dynamic>?)
              ?.map((s) => ShelterModel.fromMap(s as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }

  GisOverviewModel copyWith({
    AdminNode? admin,
    Map<String, dynamic>? reference,
    List<EmergencyServiceNode>? services,
    List<ResponderNode>? responders,
    List<RiskZoneModel>? riskZones,
    List<ShelterModel>? shelters,
  }) {
    return GisOverviewModel(
      admin: admin ?? this.admin,
      reference: reference ?? this.reference,
      services: services ?? this.services,
      responders: responders ?? this.responders,
      riskZones: riskZones ?? this.riskZones,
      shelters: shelters ?? this.shelters,
    );
  }

  // ==================== EXACT PREDEFINED DEMONSTRATION SETUP ====================

  static const AdminNode defaultAdmin = AdminNode(
    id: 'admin-hiriyur',
    name: 'Admin Command Center',
    role: 'ADMIN',
    locationName: 'Hiriyur, Karnataka',
    latitude: 13.9454,
    longitude: 76.6186,
    phone: '7892300541',
  );

  static const List<EmergencyServiceNode> defaultServices = [
    EmergencyServiceNode(
      id: 'a977eb48-1bc7-406c-95ff-29b45a4f4bdd',
      registrationId: 'AGY-FIRE-01',
      name: 'Emergency Service 1',
      type: 'Fire & Rescue Command',
      contactPhone: '9019075061',
      latitude: 13.321,
      longitude: 76.535,
      operatingRegion: 'Tiptur North Sector',
      distanceToAdminKm: 69.8,
      capabilities: ['FIRE_SUPPRESSION', 'SEARCH_RESCUE', 'HAZMAT_RESPONSE'],
    ),
    EmergencyServiceNode(
      id: 'd122622a-310d-4991-893f-6cba581b58f4',
      registrationId: 'AGY-EMS-02',
      name: 'Emergency Service 2',
      type: 'Medical & Ambulance Emergency Care',
      contactPhone: '7975419194',
      latitude: 13.182,
      longitude: 76.415,
      operatingRegion: 'Tiptur South Sector',
      distanceToAdminKm: 85.2,
      capabilities: ['MEDICAL_RESPONSE', 'AMBULANCE_RESPONSE', 'TRAUMA_CARE'],
    ),
  ];

  static const List<ResponderNode> defaultResponders = [
    ResponderNode(
      id: '96239d80-0c6a-4644-be4e-fcd384be0138',
      name: 'Authorized Ordinary Responder',
      role: 'COMMUNITY_RESPONDER',
      designation: 'Community Responder',
      agencyId: null,
      agencyName: 'Community Response Network',
      phone: '+917760589665',
      latitude: 13.258,
      longitude: 76.482,
      operatingRadiusKm: 5.0,
      availabilityStatus: 'AVAILABLE',
      distanceToAdminKm: 78.0,
      capabilities: ['FIRST_AID', 'PERIMETER_WARNING', 'SAFE_DISTANCE_TRAFFIC_SUPPORT'],
    ),
  ];
}
