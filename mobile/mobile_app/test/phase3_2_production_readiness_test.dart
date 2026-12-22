import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/services/api_service.dart';

void main() {
  group('Phase 3.2 Production Readiness & Security Posture Tests', () {
    test('Default configuration identifies local/emulator endpoints and blocks false production claims', () {
      final audit = ApiService.auditBackendConfiguration();

      expect(audit['expressUrl'], contains(':3000/api'));
      expect(audit['sihUrl'], contains(':8000/api'));
      // In default environment without deployed public HTTPS endpoints:
      expect(audit['isProductionConfigured'], isFalse);
      expect(audit['isCleartextEndpoint'], isTrue);
      expect(audit['isLoopbackOrEmulator'], isTrue);
    });

    test('ApiService.isProductionConfigured rejects cleartext or loopback URLs', () {
      expect(ApiService.isProductionConfigured, isFalse);
      expect(ApiService.isCleartextEndpoint, isTrue);
    });
  });
}
