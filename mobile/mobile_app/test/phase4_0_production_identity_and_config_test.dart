import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/services/api_service.dart';

void main() {
  group('Phase 4.0 Production Identity, Configuration Readiness & Release-Safety Tests', () {
    test('Application ID remains com.example.mobile_app pending owner approval', () {
      final gradleFile = File('android/app/build.gradle.kts');
      expect(gradleFile.existsSync(), isTrue);
      final gradleContent = gradleFile.readAsStringSync();
      expect(gradleContent, contains('applicationId = "com.example.mobile_app"'));
      expect(gradleContent, contains('namespace = "com.example.mobile_app"'));

      final googleServicesFile = File('android/app/google-services.json');
      expect(googleServicesFile.existsSync(), isTrue);
      final googleServicesContent = googleServicesFile.readAsStringSync();
      expect(googleServicesContent, contains('"package_name": "com.example.mobile_app"'));
    });

    test('ApiService.isValidProductionUrl strictly enforces TLS, public host, and non-loopback', () {
      // 1. Rejects cleartext HTTP
      expect(ApiService.isValidProductionUrl('http://api.resqai.org/api'), isFalse);
      
      // 2. Rejects loopbacks and emulator bridge
      expect(ApiService.isValidProductionUrl('https://localhost:3000/api'), isFalse);
      expect(ApiService.isValidProductionUrl('https://127.0.0.1:3000/api'), isFalse);
      expect(ApiService.isValidProductionUrl('https://10.0.2.2:3000/api'), isFalse);
      expect(ApiService.isValidProductionUrl('https://0.0.0.0:3000/api'), isFalse);

      // 3. Rejects private network IPs
      expect(ApiService.isValidProductionUrl('https://192.168.1.100/api'), isFalse);
      expect(ApiService.isValidProductionUrl('https://10.0.0.5/api'), isFalse);
      expect(ApiService.isValidProductionUrl('https://172.20.0.5/api'), isFalse);

      // 4. Rejects URLs with embedded user credentials
      expect(ApiService.isValidProductionUrl('https://admin:secret@api.resqai.org/api'), isFalse);

      // 5. Accepts valid public HTTPS endpoints
      expect(ApiService.isValidProductionUrl('https://api.resqai.org/api'), isTrue);
      expect(ApiService.isValidProductionUrl('https://sih.resqai.org/api'), isTrue);
      expect(ApiService.isValidProductionUrl('https://disaster-response.gov.in/api'), isTrue);
    });

    test('Default auditBackendConfiguration reports dev status and compile-time status', () {
      final audit = ApiService.auditBackendConfiguration();

      expect(audit.containsKey('compileTimeExpressConfigured'), isTrue);
      expect(audit.containsKey('compileTimeSihConfigured'), isTrue);
      expect(audit['isProductionConfigured'], isFalse);
      expect(audit['isCleartextEndpoint'], isTrue);
      expect(audit['isLoopbackOrEmulator'], isTrue);
      expect(audit['status'], 'DEVELOPMENT_FALLBACK');
    });

    test('Security hygiene: .gitignore protects keystore, properties, and environment files', () {
      final gitignoreFile = File('.gitignore');
      expect(gitignoreFile.existsSync(), isTrue);
      final content = gitignoreFile.readAsStringSync();

      expect(content, contains('key.properties'));
      expect(content, contains('.env'));
      expect(content, contains('*.keystore'));
      expect(content, contains('*.jks'));
    });

    test('Signing configuration in build.gradle.kts provides safe fallback to debug without committing secrets', () {
      final gradleFile = File('android/app/build.gradle.kts');
      final content = gradleFile.readAsStringSync();

      expect(content, contains('rootProject.file("key.properties")'));
      expect(content, contains('signingConfigs.getByName("release")'));
      expect(content, contains('signingConfigs.getByName("debug")'));
    });
  });
}
