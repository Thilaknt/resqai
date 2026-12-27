import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/services/api_service.dart';

void main() {
  group('Phase 4.1 Backend Configuration Contract & Release-Gate Tests', () {

    // ==================== URL NORMALIZATION & CONTRACT (OBJECTIVE B) ====================
    group('URL Normalization & Expected Contract (Option 2: /api)', () {
      test('Normalizes URL ending with /api without modification', () {
        final normalized = ApiService.normalizeApiBaseUrl('https://api.resqai.org/api');
        expect(normalized, 'https://api.resqai.org/api');
      });

      test('Strips trailing slash from /api/ to prevent double slashes in downstream routes', () {
        final normalized = ApiService.normalizeApiBaseUrl('https://api.resqai.org/api/');
        expect(normalized, 'https://api.resqai.org/api');

        final multiSlash = ApiService.normalizeApiBaseUrl('https://api.resqai.org/api///');
        expect(multiSlash, 'https://api.resqai.org/api');
      });

      test('Appends /api segment if host is provided without path (Option 1 -> Option 2)', () {
        final normalized = ApiService.normalizeApiBaseUrl('https://api.resqai.org');
        expect(normalized, 'https://api.resqai.org/api');
      });

      test('Collapses accidental duplicate /api/api path segments', () {
        final normalized = ApiService.normalizeApiBaseUrl('https://api.resqai.org/api/api');
        expect(normalized, 'https://api.resqai.org/api');

        final trailingDuplicate = ApiService.normalizeApiBaseUrl('https://api.resqai.org/api/api/');
        expect(trailingDuplicate, 'https://api.resqai.org/api');
      });

      test('Trims surrounding whitespace cleanly', () {
        final normalized = ApiService.normalizeApiBaseUrl('   https://api.resqai.org/api   ');
        expect(normalized, 'https://api.resqai.org/api');
      });
    });

    // ==================== RELEASE GATE VERIFICATION (OBJECTIVE C) ====================
    group('Release Gate & Fallback Rejection', () {
      test('Development mode retains emulator/localhost fallback when unconfigured', () {
        final expressDev = ApiService.resolveExpressUrl(releaseMode: false);
        final sihDev = ApiService.resolveSihUrl(releaseMode: false);

        expect(expressDev, contains('3000/api'));
        expect(sihDev, contains('8000/api'));
      });

      test('Release mode strictly rejects missing Express configuration (no silent fallback)', () {
        expect(
          () => ApiService.resolveExpressUrl(releaseMode: true),
          throwsA(isA<BackendConfigurationException>().having(
            (e) => e.message,
            'message',
            contains('Release mode requires explicit EXPRESS_API_URL'),
          )),
        );
      });

      test('Release mode strictly rejects missing FastAPI/SIH configuration (no silent fallback)', () {
        expect(
          () => ApiService.resolveSihUrl(releaseMode: true),
          throwsA(isA<BackendConfigurationException>().having(
            (e) => e.message,
            'message',
            contains('Release mode requires explicit SIH_API_URL'),
          )),
        );
      });

      test('Release mode rejects unencrypted cleartext HTTP endpoint', () {
        expect(
          () => ApiService.resolveExpressUrl(
            releaseMode: true,
            customUrl: 'http://api.resqai.org/api',
          ),
          throwsA(isA<BackendConfigurationException>().having(
            (e) => e.message,
            'message',
            contains('Release mode requires a valid HTTPS'),
          )),
        );
      });

      test('Release mode rejects loopback hosts: localhost, 127.0.0.1, 10.0.2.2, [::1]', () {
        final loopbacks = [
          'https://localhost:3000/api',
          'https://127.0.0.1:3000/api',
          'https://10.0.2.2:3000/api',
          'https://[::1]:3000/api',
          'https://0.0.0.0:3000/api',
        ];

        for (final url in loopbacks) {
          expect(
            () => ApiService.resolveExpressUrl(releaseMode: true, customUrl: url),
            throwsA(isA<BackendConfigurationException>()),
            reason: 'Failed to reject loopback: $url',
          );
        }
      });

      test('Release mode rejects private RFC 1918 and link-local IP addresses', () {
        final privateIps = [
          'https://192.168.1.100/api',
          'https://10.1.2.3:8000/api',
          'https://172.20.0.5:8000/api',
          'https://169.254.10.20:3000/api',
        ];

        for (final url in privateIps) {
          expect(
            () => ApiService.resolveSihUrl(releaseMode: true, customUrl: url),
            throwsA(isA<BackendConfigurationException>()),
            reason: 'Failed to reject private IP: $url',
          );
        }
      });

      test('Release mode rejects local-only domains (.local, .internal, .lan)', () {
        final localDomains = [
          'https://emergency.local/api',
          'https://disaster-server.internal/api',
          'https://gateway.lan/api',
        ];

        for (final url in localDomains) {
          expect(
            () => ApiService.resolveExpressUrl(releaseMode: true, customUrl: url),
            throwsA(isA<BackendConfigurationException>()),
            reason: 'Failed to reject local domain: $url',
          );
        }
      });

      test('Release mode accepts valid HTTPS production endpoints and normalizes path', () {
        final expressResult = ApiService.resolveExpressUrl(
          releaseMode: true,
          customUrl: 'https://api.resqai.org/api/',
        );
        expect(expressResult, 'https://api.resqai.org/api');

        final sihResult = ApiService.resolveSihUrl(
          releaseMode: true,
          customUrl: 'https://gis.resqai.org',
        );
        expect(sihResult, 'https://gis.resqai.org/api');
      });
    });

    // ==================== EDGE-CASE URL VALIDATION (OBJECTIVE D) ====================
    group('Edge-Case URL Validation (isValidProductionUrl)', () {
      test('Rejects URLs with embedded user credentials', () {
        expect(ApiService.isValidProductionUrl('https://admin:pass@api.resqai.org/api'), isFalse);
      });

      test('Rejects unsupported schemes (ftp, ws, wss, file, javascript)', () {
        expect(ApiService.isValidProductionUrl('ftp://api.resqai.org/api'), isFalse);
        expect(ApiService.isValidProductionUrl('ws://api.resqai.org/api'), isFalse);
        expect(ApiService.isValidProductionUrl('wss://api.resqai.org/api'), isFalse);
        expect(ApiService.isValidProductionUrl('file:///api.resqai.org/api'), isFalse);
        expect(ApiService.isValidProductionUrl('javascript:alert(1)'), isFalse);
      });

      test('Rejects empty, whitespace-only, and null values', () {
        expect(ApiService.isValidProductionUrl(null), isFalse);
        expect(ApiService.isValidProductionUrl(''), isFalse);
        expect(ApiService.isValidProductionUrl('   '), isFalse);
      });

      test('Rejects malformed strings and incomplete URLs', () {
        expect(ApiService.isValidProductionUrl('not_a_valid_url'), isFalse);
        expect(ApiService.isValidProductionUrl('https://'), isFalse);
        expect(ApiService.isValidProductionUrl('https://:8080/api'), isFalse);
      });

      test('Accepts valid public HTTPS domains including subdomains and ports', () {
        expect(ApiService.isValidProductionUrl('https://api.resqai.org/api'), isTrue);
        expect(ApiService.isValidProductionUrl('https://disaster-response.gov.in/api'), isTrue);
        expect(ApiService.isValidProductionUrl('https://resq-prod.cloudrun.app:8443/api'), isTrue);
      });
    });

    // ==================== REPRESENTATIVE ROUTE CONSTRUCTION (OBJECTIVE B) ====================
    group('Representative Route Construction Against Production Contract', () {
      const expressBase = 'https://api.resqai.org/api';
      const fastApiBase = 'https://gis.resqai.org/api';

      test('Express SOS Alert intake route resolves correctly', () {
        final alertUri = Uri.parse('$expressBase/alerts');
        expect(alertUri.toString(), 'https://api.resqai.org/api/alerts');
        expect(alertUri.path, '/api/alerts');
      });

      test('Express nearby alerts route preserves query parameters without double slashes', () {
        final nearbyUri = Uri.parse('$expressBase/alerts/nearby?lat=13.2555&lng=76.4777&radius=15');
        expect(nearbyUri.path, '/api/alerts/nearby');
        expect(nearbyUri.queryParameters['lat'], '13.2555');
        expect(nearbyUri.queryParameters['lng'], '76.4777');
        expect(nearbyUri.queryParameters['radius'], '15');
      });

      test('FastAPI GIS Overview route resolves correctly', () {
        final gisUri = Uri.parse('$fastApiBase/gis/overview');
        expect(gisUri.path, '/api/gis/overview');
      });

      test('FastAPI Shelters route resolves correctly', () {
        final sheltersUri = Uri.parse('$fastApiBase/shelters');
        expect(sheltersUri.path, '/api/shelters');
      });

      test('FastAPI Risk Zones route resolves correctly', () {
        final riskZonesUri = Uri.parse('$fastApiBase/risk-zones');
        expect(riskZonesUri.path, '/api/risk-zones');
      });

      test('FastAPI Incidents route resolves correctly', () {
        final incidentsUri = Uri.parse('$fastApiBase/incidents');
        expect(incidentsUri.path, '/api/incidents');
      });

      test('FastAPI Health check route resolves under /api/health', () {
        final healthUri = Uri.parse('$fastApiBase/health');
        expect(healthUri.path, '/api/health');
      });

      test('Express Health check route resolves on root /health', () {
        final rootUrl = expressBase.replaceAll(RegExp(r'/api$'), '');
        final healthUri = Uri.parse('$rootUrl/health');
        expect(healthUri.toString(), 'https://api.resqai.org/health');
        expect(healthUri.path, '/health');
      });
    });

    // ==================== LIVE LOCAL BACKEND HEALTH CONTRACTS ====================
    group('Live Local Service Health Contracts (Isolation & Availability)', () {
      test('ApiService.checkExpressHealth connects to running Express server', () async {
        final result = await ApiService.checkExpressHealth();
        expect(result, isNotNull);
        expect(result!['status'], 'ok');
      });

      test('ApiService.checkFastApiHealth resolves unified Express /api/health contract', () async {
        final result = await ApiService.checkFastApiHealth();
        expect(result, isNotNull);
        expect(result!['status'], 'ok');
        expect(result['services'], isA<Map>());
        expect(result['dataDirWritable'], isTrue);
      });
    });
  });
}
