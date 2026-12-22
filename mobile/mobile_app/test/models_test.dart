import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/shelter_model.dart';
import 'package:mobile_app/models/weather_model.dart';
import 'package:mobile_app/models/disaster_alert_model.dart';
import 'package:mobile_app/models/risk_zone_model.dart';
import 'package:mobile_app/models/damage_assessment_model.dart';
import 'package:mobile_app/models/relief_request_model.dart';
import 'package:mobile_app/models/recovery_task_model.dart';
import 'package:mobile_app/models/volunteer_model.dart';
import 'package:mobile_app/models/assignment_model.dart';

void main() {
  group('SIH Models Foundation Tests', () {
    test('ShelterModel computes occupancy and serialization accurately', () {
      final shelter = ShelterModel(
        id: 'shelter-1',
        name: 'Tiptur Community Hall',
        capacity: 200,
        currentOccupancy: 50,
        latitude: 13.2650,
        longitude: 76.4760,
        facilities: ['food', 'medical', 'generator'],
        createdAt: DateTime.now(),
      );

      expect(shelter.occupancyRate, equals(0.25));
      expect(shelter.isFull, isFalse);
      expect(shelter.availableSpots, equals(150));

      final map = shelter.toMap();
      final roundTrip = ShelterModel.fromMap(map);
      expect(roundTrip.name, equals('Tiptur Community Hall'));
      expect(roundTrip.capacity, equals(200));
      expect(roundTrip.facilities.length, equals(3));
    });

    test('ReliefRequestModel enforces mathematical lifecycle invariant', () {
      final request = ReliefRequestModel(
        id: 'req-101',
        location: 'Sector 4',
        itemName: 'Water Purification Tablets',
        quantityRequested: 100,
        quantityAllocated: 60,
        quantityDistributed: 40,
        requestedAt: DateTime.now(),
        createdAt: DateTime.now(),
      );

      expect(request.remainingToAllocate, equals(40));
      expect(request.remainingToDistribute, equals(20));
      expect(request.fulfillmentRate, equals(0.4));
      expect(request.isFulfilled, isFalse);

      final map = request.toMap();
      final roundTrip = ReliefRequestModel.fromMap(map);
      expect(roundTrip.quantityRequested, equals(100));
      expect(roundTrip.quantityAllocated, equals(60));
      expect(roundTrip.quantityDistributed, equals(40));
    });

    test('RiskZoneModel computes geographic containment correctly', () {
      final zone = RiskZoneModel(
        id: 'zone-1',
        name: 'River Floodplain',
        latitude: 13.2650,
        longitude: 76.4760,
        radiusKm: 2.5,
        createdAt: DateTime.now(),
      );

      // Same coordinate is 0 km away -> contained
      expect(zone.containsLocation(13.2650, 76.4760), isTrue);
      // Coordinates far away (e.g. 10+ km) -> not contained
      expect(zone.containsLocation(13.5000, 76.8000), isFalse);
    });

    test('WeatherModel flags elevated and high risk properly', () {
      final normalWeather = WeatherModel(
        latitude: 13.2650,
        longitude: 76.4760,
        locationName: 'Tiptur',
        temperature: 26.0,
        windSpeed: 10.0,
        precipitation: 2.0,
        weatherCode: 1,
        weatherCondition: 'Mainly Clear',
        riskLevel: 'LOW',
        riskAdvisory: 'Normal conditions',
        timestamp: DateTime.now(),
      );
      expect(normalWeather.isElevatedRisk, isFalse);

      final severeWeather = WeatherModel(
        latitude: 13.2650,
        longitude: 76.4760,
        locationName: 'Tiptur',
        temperature: 28.0,
        windSpeed: 60.0,
        precipitation: 45.0,
        weatherCode: 95,
        weatherCondition: 'Thunderstorm',
        riskLevel: 'HIGH',
        riskAdvisory: 'Gale wind alert',
        timestamp: DateTime.now(),
      );
      expect(severeWeather.isElevatedRisk, isTrue);
      expect(severeWeather.isHighRisk, isTrue);
    });

    test('DamageAssessmentModel serialization and validation status', () {
      final assessment = DamageAssessmentModel(
        id: 'dmg-1',
        incidentId: 'inc-99',
        estimatedDamageLevel: 'SEVERE',
        peopleAffected: 45,
        buildingsDamaged: 12,
        isHumanVerified: true,
        createdAt: DateTime.now(),
      );

      expect(assessment.isVerified, isTrue);
      expect(assessment.isSevere, isTrue);

      final map = assessment.toMap();
      final roundTrip = DamageAssessmentModel.fromMap(map);
      expect(roundTrip.peopleAffected, equals(45));
      expect(roundTrip.buildingsDamaged, equals(12));
    });

    test('AssignmentModel tracks dispatch lifecycle states', () {
      final assignment = AssignmentModel(
        id: 'asg-1',
        incidentId: 'inc-1',
        status: 'EN_ROUTE',
        assignedAt: DateTime.now(),
        enRouteAt: DateTime.now(),
      );

      expect(assignment.isEnRoute, isTrue);
      expect(assignment.hasArrived, isFalse);
      expect(assignment.isFinished, isFalse);
    });

    test('DisasterAlertModel identifies critical and warning severity', () {
      final capAlert = DisasterAlertModel(
        id: 'cap-1',
        title: 'Flash Flood Emergency',
        message: 'Severe flash flooding near river basin',
        severity: 'CRITICAL',
        isExternalCap: true,
        capIdentifier: 'CAP-NDMA-2026-001',
        createdAt: DateTime.now(),
      );

      expect(capAlert.isCritical, isTrue);
      expect(capAlert.isExternalCap, isTrue);
      expect(capAlert.isActive, isTrue);

      final map = capAlert.toMap();
      final roundTrip = DisasterAlertModel.fromMap(map);
      expect(roundTrip.capIdentifier, equals('CAP-NDMA-2026-001'));
      expect(roundTrip.isCritical, isTrue);
    });

    test('RecoveryTaskModel tracks completion and progress', () {
      final task = RecoveryTaskModel(
        id: 'rec-1',
        title: 'Bridge Restoration',
        taskType: 'INFRASTRUCTURE_REPAIR',
        progressPercent: 75,
        status: 'IN_PROGRESS',
        createdAt: DateTime.now(),
      );

      expect(task.isInProgress, isTrue);
      expect(task.isCompleted, isFalse);
      expect(task.progressPercent, equals(75));

      final map = task.toMap();
      final roundTrip = RecoveryTaskModel.fromMap(map);
      expect(roundTrip.title, equals('Bridge Restoration'));
      expect(roundTrip.progressPercent, equals(75));
    });

    test('VolunteerModel and Skills parsing', () {
      final volunteer = VolunteerModel(
        id: 'vol-1',
        volunteerCode: 'V-042',
        name: 'Rahul Sharma',
        skills: [
          VolunteerSkillModel(id: 'sk-1', skill: 'First Aid'),
          VolunteerSkillModel(id: 'sk-2', skill: 'Search & Rescue'),
        ],
        createdAt: DateTime.now(),
      );

      expect(volunteer.isAvailable, isTrue);
      expect(volunteer.skills.length, equals(2));

      final map = volunteer.toMap();
      final roundTrip = VolunteerModel.fromMap(map);
      expect(roundTrip.skills.length, equals(2));
      expect(roundTrip.skills.first.skill, equals('First Aid'));
    });
  });
}
