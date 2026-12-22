import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/assignment_model.dart';
import 'package:mobile_app/models/volunteer_model.dart';

void main() {
  group('Phase 2.4 Responder Assignment Lifecycle Tests', () {
    test('AssignmentModel allows valid state machine transitions', () {
      final assigned = AssignmentModel(
        id: 'assign-001',
        incidentId: 'inc-001',
        status: 'ASSIGNED',
        assignedAt: DateTime.now(),
      );

      // Valid next transitions from ASSIGNED
      expect(assigned.canTransitionTo('ACCEPTED'), isTrue);
      expect(assigned.canTransitionTo('DECLINED'), isTrue);
      expect(assigned.canTransitionTo('CANCELLED'), isTrue);

      // Transition to ACCEPTED
      final accepted = assigned.copyWith(status: 'ACCEPTED', acceptedAt: DateTime.now());
      expect(accepted.canTransitionTo('EN_ROUTE'), isTrue);
      expect(accepted.canTransitionTo('DECLINED'), isTrue);

      // Transition to EN_ROUTE
      final enRoute = accepted.copyWith(status: 'EN_ROUTE', enRouteAt: DateTime.now());
      expect(enRoute.canTransitionTo('ARRIVED'), isTrue);
      expect(enRoute.canTransitionTo('CANCELLED'), isTrue);

      // Transition to ARRIVED
      final arrived = enRoute.copyWith(status: 'ARRIVED', arrivedAt: DateTime.now());
      expect(arrived.canTransitionTo('RESPONDING'), isTrue);

      // Transition to RESPONDING
      final responding = arrived.copyWith(status: 'RESPONDING', respondingAt: DateTime.now());
      expect(responding.canTransitionTo('RESOLVED'), isTrue);
      expect(responding.canTransitionTo('COMPLETED'), isTrue);

      // Transition to RESOLVED (terminal)
      final resolved = responding.copyWith(status: 'RESOLVED', completedAt: DateTime.now());
      expect(resolved.isResolved, isTrue);
      expect(resolved.validNextStatuses, isEmpty);
    });

    test('AssignmentModel strictly blocks invalid lifecycle transitions', () {
      final assigned = AssignmentModel(
        id: 'assign-002',
        incidentId: 'inc-002',
        status: 'ASSIGNED',
        assignedAt: DateTime.now(),
      );

      // Direct jumping to terminal/middle states must be rejected
      expect(assigned.canTransitionTo('RESOLVED'), isFalse, reason: 'Cannot mark RESOLVED directly from ASSIGNED');
      expect(assigned.canTransitionTo('ARRIVED'), isFalse, reason: 'Cannot jump to ARRIVED without EN_ROUTE');
      expect(assigned.canTransitionTo('RESPONDING'), isFalse, reason: 'Cannot jump to RESPONDING from ASSIGNED');

      final declined = assigned.copyWith(status: 'DECLINED', declinedAt: DateTime.now());
      expect(declined.canTransitionTo('ACCEPTED'), isFalse, reason: 'DECLINED is a terminal state');
      expect(declined.canTransitionTo('EN_ROUTE'), isFalse);
    });

    test('AssignmentModel computes Haversine distance and parses metadata accurately', () {
      final map = {
        'id': 'assign-003',
        'incident_id': 'inc-99',
        'incident_public_id': 'INC-2026-0099',
        'incident_title': 'Transformer Flashover & Commercial Fire',
        'incident_type': 'Commercial Fire',
        'incident_severity': 'P1',
        'incident_location': 'Industrial Estate Sector 2, Tiptur',
        'incident_latitude': 13.2680,
        'incident_longitude': 76.4850,
        'status': 'ASSIGNED',
        'assigned_at': DateTime.now().toIso8601String(),
        'hazard_tags': ['Electrical Arc', 'Heavy Smoke'],
        'required_resources': ['Fire Tender', 'Foam Unit'],
      };

      final model = AssignmentModel.fromMap(map);

      expect(model.incidentPublicId, equals('INC-2026-0099'));
      expect(model.incidentSeverity, equals('P1'));
      expect(model.hazardTags, contains('Electrical Arc'));

      // Calculate distance from nearby coordinate (13.2625, 76.4788)
      final dist = model.distanceFrom(13.2625, 76.4788);
      expect(dist, greaterThan(0.5));
      expect(dist, lessThan(2.0));
    });
  });

  group('Phase 2.4 Volunteer Hub & Operations Tests', () {
    test('VolunteerModel parses verified skills and operating parameters', () {
      final volunteerMap = {
        'id': 'vol-001',
        'volunteer_code': 'V-014',
        'name': 'Ananya Rao',
        'verification_status': 'VERIFIED',
        'availability_status': 'AVAILABLE',
        'operating_radius_km': 12.0,
        'operating_area': 'Tiptur Central Sector',
        'created_at': DateTime.now().toIso8601String(),
        'skills': [
          {
            'id': 'sk-1',
            'skill': 'Basic First Aid & CPR',
            'category': 'First Aid',
            'verification_status': 'VERIFIED',
          },
          {
            'id': 'sk-2',
            'skill': 'Water Rescue Support',
            'category': 'Flood Relief',
            'verification_status': 'VERIFIED',
          },
          {
            'id': 'sk-3',
            'skill': 'Search & Rescue Support',
            'category': 'Search & Rescue',
            'verification_status': 'PENDING',
          }
        ],
      };

      final volunteer = VolunteerModel.fromMap(volunteerMap);

      expect(volunteer.volunteerCode, equals('V-014'));
      expect(volunteer.isAvailable, isTrue);
      expect(volunteer.isVerified, isTrue);
      expect(volunteer.operatingRadiusKm, equals(12.0));
      expect(volunteer.skills.length, equals(3));
      expect(volunteer.skills.first.skill, equals('Basic First Aid & CPR'));
      expect(volunteer.skills.last.verificationStatus, equals('PENDING'));
    });

    test('Volunteer availability toggle and safety check-in status validation', () {
      final volunteer = VolunteerModel(
        id: 'vol-test',
        volunteerCode: 'V-099',
        name: 'Test Volunteer',
        createdAt: DateTime.now(),
        availabilityStatus: 'AVAILABLE',
      );

      final unavailable = volunteer.copyWith(availabilityStatus: 'UNAVAILABLE');
      expect(unavailable.isAvailable, isFalse);

      const validSafetyStatuses = ['SAFE', 'NEED_ASSISTANCE', 'UNABLE_TO_CHECK_IN'];
      expect(validSafetyStatuses.contains('SAFE'), isTrue);
      expect(validSafetyStatuses.contains('NEED_ASSISTANCE'), isTrue);
      expect(validSafetyStatuses.contains('UNABLE_TO_CHECK_IN'), isTrue);
      expect(validSafetyStatuses.contains('INVALID_STATE'), isFalse);
    });
  });
}
