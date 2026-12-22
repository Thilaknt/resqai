import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/disaster_alert_model.dart';
import 'package:mobile_app/models/weather_model.dart';
import 'package:mobile_app/models/risk_zone_model.dart';
import 'package:mobile_app/models/shelter_model.dart';

void main() {
  group('Phase 2.3 Disaster Intelligence Tests', () {
    test('Official SACHET / CAP Alert parsing and prioritization', () {
      final now = DateTime.now();
      final capMap = {
        'identifier': 'CAP-NDMA-2026-KAR-0841',
        'sender': 'NDMA / KSDMA (Karnataka State Disaster Management Authority)',
        'sent': now.subtract(const Duration(minutes: 30)).toIso8601String(),
        'status': 'Actual',
        'msg_type': 'Alert',
        'event': 'HEAVY RAINFALL & FLASH FLOOD WARNING',
        'urgency': 'Immediate',
        'severity': 'Severe',
        'headline': 'Red Alert: Heavy to Very Heavy Rainfall expected in Tumakuru & Hassan Districts',
        'description': 'Continuous torrential rainfall recorded over Tiptur and adjacent taluks.',
        'instruction': 'Move to elevated ground or designated evacuation shelters.',
        'area_desc': 'Tiptur, Hiriyur, Turuvekere Taluks',
        'expires': now.add(const Duration(hours: 12)).toIso8601String(),
        'source': 'SACHET / NDMA CAP v1.2 Official Broadcast',
        'is_external_cap': true,
      };

      final alert = DisasterAlertModel.fromMap(capMap);

      expect(alert.isExternalCap, isTrue);
      expect(alert.capIdentifier, 'CAP-NDMA-2026-KAR-0841');
      expect(alert.title, contains('Red Alert'));
      expect(alert.sender, contains('KSDMA'));
      expect(alert.instruction, contains('Move to elevated ground'));
      expect(alert.areaDesc, contains('Tiptur'));
      expect(alert.isExpired, isFalse);
      expect(alert.isActive, isTrue);
    });

    test('Expired Disaster Alert evaluation', () {
      final pastDate = DateTime.now().subtract(const Duration(hours: 2));
      final expiredAlert = DisasterAlertModel(
        id: 'alt_002',
        title: 'Past Gale Wind Advisory',
        message: 'Wind gusts subsiding.',
        severity: 'INFO',
        createdAt: pastDate.subtract(const Duration(hours: 4)),
        issuedAt: pastDate.subtract(const Duration(hours: 4)),
        expiresAt: pastDate,
      );

      expect(expiredAlert.isExpired, isTrue);
      expect(expiredAlert.isActive, isFalse);
    });

    test('Open-Meteo Weather Model parsing and elevated risk detection', () {
      final weatherMap = {
        'latitude': 13.2650,
        'longitude': 76.4760,
        'location_name': 'Tiptur Flood Monitoring Zone',
        'temperature': 28.5,
        'temperature_unit': '°C',
        'wind_speed': 22.4,
        'wind_speed_unit': 'km/h',
        'precipitation': 18.2,
        'precipitation_unit': 'mm/h',
        'weather_code': 65,
        'weather_condition': 'Rain: Heavy',
        'humidity': 88,
        'risk_level': 'ELEVATED',
        'risk_advisory': 'High precipitation detected. Flood basin under observation.',
        'source': 'Open-Meteo Weather Intelligence',
        'timestamp': DateTime.now().toIso8601String(),
      };

      final weather = WeatherModel.fromMap(weatherMap);

      expect(weather.temperature, 28.5);
      expect(weather.precipitation, 18.2);
      expect(weather.humidity, 88);
      expect(weather.isElevatedRisk, isTrue);
      expect(weather.isHighRisk, isFalse);
      expect(weather.weatherCondition, 'Rain: Heavy');
    });

    test('RiskZoneModel spatial proximity and containment evaluation', () {
      // Center at (13.2650, 76.4760) with 2.5 km radius
      final zone = RiskZoneModel(
        id: 'zone_tiptur_flood',
        name: 'Hemavathi River Flood Plain',
        riskType: 'FLOOD',
        severity: 'HIGH',
        latitude: 13.2650,
        longitude: 76.4760,
        radiusKm: 2.5,
        createdAt: DateTime.now(),
      );

      // Point inside (0.5 km away)
      expect(zone.containsLocation(13.2680, 76.4780), isTrue);

      // Point outside (10 km away)
      expect(zone.containsLocation(13.3500, 76.5500), isFalse);

      final distKm = zone.distanceFrom(13.3500, 76.5500);
      expect(distKm, greaterThan(5.0));
    });

    test('ShelterModel capacity, occupancy, and distance sorting', () {
      final shelter1 = ShelterModel(
        id: 'sh_01',
        name: 'Tiptur Stadium Evacuation Shelter',
        shelterType: 'STADIUM',
        capacity: 500,
        currentOccupancy: 450,
        latitude: 13.2670,
        longitude: 76.4780, // ~0.3 km from user
        status: 'OPERATIONAL',
        createdAt: DateTime.now(),
      );

      final shelter2 = ShelterModel(
        id: 'sh_02',
        name: 'Hiriyur Government High School',
        shelterType: 'HIGH_SCHOOL',
        capacity: 200,
        currentOccupancy: 200,
        latitude: 13.3500,
        longitude: 76.6000, // ~16 km from user
        status: 'FULL',
        createdAt: DateTime.now(),
      );

      expect(shelter1.occupancyRate, closeTo(0.90, 0.01));
      expect(shelter1.availableSpots, 50);
      expect(shelter1.isFull, isFalse);

      expect(shelter2.occupancyRate, closeTo(1.00, 0.01));
      expect(shelter2.availableSpots, 0);
      expect(shelter2.isFull, isTrue);

      const userLat = 13.2650;
      const userLng = 76.4760;

      final dist1 = shelter1.distanceFrom(userLat, userLng);
      final dist2 = shelter2.distanceFrom(userLat, userLng);

      expect(dist1, lessThan(dist2));

      // Test sorting
      final list = [shelter2, shelter1];
      list.sort((a, b) => a.distanceFrom(userLat, userLng).compareTo(b.distanceFrom(userLat, userLng)));

      expect(list.first.id, 'sh_01');
      expect(list.last.id, 'sh_02');
    });
  });
}
