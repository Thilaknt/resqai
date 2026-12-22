class VolunteerSkillModel {
  final String id;
  final String skill;
  final String category; // First Aid, Search & Rescue, Logistics, Medical, Transportation, Translation
  final String verificationStatus; // PENDING, VERIFIED, REJECTED
  final DateTime? verifiedAt;

  VolunteerSkillModel({
    required this.id,
    required this.skill,
    this.category = 'First Aid',
    this.verificationStatus = 'VERIFIED',
    this.verifiedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'skill': skill,
      'category': category,
      'verification_status': verificationStatus,
      'verified_at': verifiedAt?.toIso8601String(),
    };
  }

  factory VolunteerSkillModel.fromMap(Map<String, dynamic> map) {
    return VolunteerSkillModel(
      id: map['id']?.toString() ?? '',
      skill: map['skill'] ?? '',
      category: map['category'] ?? 'First Aid',
      verificationStatus: map['verification_status'] ?? map['verificationStatus'] ?? 'VERIFIED',
      verifiedAt: map['verified_at'] != null ? DateTime.tryParse(map['verified_at'].toString()) : null,
    );
  }
}

class VolunteerModel {
  final String id;
  final String volunteerCode;
  final String name;
  final String? userId;
  final String verificationStatus; // PENDING, VERIFIED, REJECTED
  final String availabilityStatus; // AVAILABLE, UNAVAILABLE
  final double operatingRadiusKm;
  final String operatingArea;
  final String? phone;
  final String? email;
  final double latitude;
  final double longitude;
  final List<VolunteerSkillModel> skills;
  final DateTime createdAt;

  VolunteerModel({
    required this.id,
    required this.volunteerCode,
    required this.name,
    this.userId,
    this.verificationStatus = 'VERIFIED',
    this.availabilityStatus = 'AVAILABLE',
    this.operatingRadiusKm = 10.0,
    this.operatingArea = 'Local Disaster Response Sector',
    this.phone,
    this.email,
    this.latitude = 0.0,
    this.longitude = 0.0,
    this.skills = const [],
    required this.createdAt,
  });

  bool get isAvailable => availabilityStatus == 'AVAILABLE';
  bool get isVerified => verificationStatus == 'VERIFIED';

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'volunteer_code': volunteerCode,
      'name': name,
      'user_id': userId,
      'verification_status': verificationStatus,
      'availability_status': availabilityStatus,
      'operating_radius_km': operatingRadiusKm,
      'operating_area': operatingArea,
      'phone': phone,
      'email': email,
      'latitude': latitude,
      'longitude': longitude,
      'skills': skills.map((s) => s.toMap()).toList(),
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory VolunteerModel.fromMap(Map<String, dynamic> map, [String? docId]) {
    List<VolunteerSkillModel> parsedSkills = [];
    if (map['skills'] is List) {
      parsedSkills = (map['skills'] as List).map((s) {
        if (s is Map<String, dynamic>) {
          return VolunteerSkillModel.fromMap(s);
        } else if (s is String) {
          return VolunteerSkillModel(id: s, skill: s);
        }
        return VolunteerSkillModel(id: '', skill: s.toString());
      }).toList();
    }

    return VolunteerModel(
      id: docId ?? map['id']?.toString() ?? '',
      volunteerCode: map['volunteer_code'] ?? map['volunteerCode'] ?? 'V-001',
      name: map['name'] ?? 'Volunteer',
      userId: map['user_id']?.toString() ?? map['userId']?.toString(),
      verificationStatus: map['verification_status'] ?? map['verificationStatus'] ?? 'VERIFIED',
      availabilityStatus: map['availability_status'] ?? map['availabilityStatus'] ?? 'AVAILABLE',
      operatingRadiusKm: (map['operating_radius_km'] as num?)?.toDouble() ?? 10.0,
      operatingArea: map['operating_area'] ?? 'Local Disaster Sector',
      phone: map['phone'],
      email: map['email'],
      latitude: (map['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 0.0,
      skills: parsedSkills,
      createdAt: map['created_at'] != null 
          ? DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now() 
          : DateTime.now(),
    );
  }

  VolunteerModel copyWith({
    String? id,
    String? volunteerCode,
    String? name,
    String? userId,
    String? verificationStatus,
    String? availabilityStatus,
    double? operatingRadiusKm,
    String? operatingArea,
    String? phone,
    String? email,
    double? latitude,
    double? longitude,
    List<VolunteerSkillModel>? skills,
    DateTime? createdAt,
  }) {
    return VolunteerModel(
      id: id ?? this.id,
      volunteerCode: volunteerCode ?? this.volunteerCode,
      name: name ?? this.name,
      userId: userId ?? this.userId,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      availabilityStatus: availabilityStatus ?? this.availabilityStatus,
      operatingRadiusKm: operatingRadiusKm ?? this.operatingRadiusKm,
      operatingArea: operatingArea ?? this.operatingArea,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      skills: skills ?? this.skills,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
