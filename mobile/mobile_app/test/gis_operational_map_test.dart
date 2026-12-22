import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/gis_overview_model.dart';
import 'package:mobile_app/providers/gis_provider.dart';

void main() {
  group('Phase 2.7 GIS & Operational Demonstration Setup Parity', () {
    test('Default GisOverviewModel fallback preserves exact Web demonstration records', () {
      final overview = GisOverviewModel(
        admin: GisOverviewModel.defaultAdmin,
        reference: const {
          'name': 'Tiptur, Karnataka',
          'latitude': 13.2555,
          'longitude': 76.4777,
        },
        services: GisOverviewModel.defaultServices,
        responders: GisOverviewModel.defaultResponders,
        riskZones: [],
        shelters: [],
      );

      // Verify Admin Command Center
      expect(overview.admin.name, 'Admin Command Center');
      expect(overview.admin.phone, '7892300541');
      expect(overview.admin.locationName, 'Hiriyur, Karnataka');
      expect(overview.admin.latitude, closeTo(13.9454, 0.0001));
      expect(overview.admin.longitude, closeTo(76.6186, 0.0001));

      // Verify Exactly 2 Configured Official Emergency Services
      expect(overview.services.length, 2);
      final s1 = overview.services.firstWhere((s) => s.name == 'Emergency Service 1');
      expect(s1.latitude, closeTo(13.321, 0.001));
      expect(s1.longitude, closeTo(76.535, 0.001));
      expect(s1.type, contains('Fire'));
      expect(s1.contactPhone, '9019075061');

      final s2 = overview.services.firstWhere((s) => s.name == 'Emergency Service 2');
      expect(s2.latitude, closeTo(13.182, 0.001));
      expect(s2.longitude, closeTo(76.415, 0.001));
      expect(s2.type, contains('Medical'));
      expect(s2.contactPhone, '7975419194');

      // Verify no demonstration emergency services remain
      expect(overview.services.any((s) => s.name.contains('Service 3') || s.name.contains('Service 4') || s.name.contains('Service 5')), isFalse);

      // Verify exactly ONE Authorized Ordinary Responder (+917760589665)
      expect(overview.responders.length, 1);
      final r1 = overview.responders.first;
      expect(r1.role, 'COMMUNITY_RESPONDER');
      expect(r1.phone, '+917760589665');
      expect(r1.latitude, closeTo(13.258, 0.001));
      expect(r1.longitude, closeTo(76.482, 0.001));
    });

    test('GisOverviewModel parses JSON payload correctly from FastAPI /api/gis/overview', () {
      final jsonPayload = {
        'admin': {
          'id': 'b816591c-d488-4cec-a53c-a01df18a2c2b',
          'name': 'System Administrator',
          'role': 'ADMIN',
          'phone': '7892300541',
          'location_name': 'Hiriyur, Karnataka',
          'latitude': 13.9454,
          'longitude': 76.6186,
        },
        'services': [
          {
            'id': 'a977eb48-1bc7-406c-95ff-29b45a4f4bdd',
            'name': 'Emergency Service 1',
            'type': 'FIRE',
            'contact_phone': '9019075061',
            'latitude': 13.321,
            'longitude': 76.535,
            'capabilities': ['fire_suppression', 'hazmat', 'extrication'],
          }
        ],
        'responders': [
          {
            'id': '96239d80-0c6a-4644-be4e-fcd384be0138',
            'name': 'Responder 1-A',
            'phone': '9019075061',
            'role': 'Field Responder',
            'agency_id': 'a977eb48-1bc7-406c-95ff-29b45a4f4bdd',
            'agency_name': 'Emergency Service 1',
            'latitude': 13.275,
            'longitude': 76.500,
            'availability_status': 'AVAILABLE',
            'operating_radius_km': 5.0,
            'capabilities': ['fire_suppression'],
          }
        ],
      };

      final parsed = GisOverviewModel.fromMap(jsonPayload);
      expect(parsed.admin.phone, '7892300541');
      expect(parsed.services.length, 1);
      expect(parsed.services.first.name, 'Emergency Service 1');
      expect(parsed.services.first.capabilities, contains('fire_suppression'));
      expect(parsed.responders.length, 1);
      expect(parsed.responders.first.name, 'Responder 1-A');
    });

    test('GisProvider filter selection and marker selection work smoothly', () {
      final provider = GisProvider();

      // Check initial filter defaults
      expect(provider.selectedFilter, GisFilter.all);
      expect(provider.services.length, 2);
      expect(provider.responders.length, 1);
      expect(provider.admin.name, 'Admin Command Center');

      // Change filter
      provider.setFilter(GisFilter.services);
      expect(provider.selectedFilter, GisFilter.services);

      // Selected item selection
      expect(provider.selectedItem, isNull);
      final service = provider.services.first;
      provider.selectItem(service);
      expect(provider.selectedItem, equals(service));

      provider.clearSelection();
      expect(provider.selectedItem, isNull);
    });
  });
}
