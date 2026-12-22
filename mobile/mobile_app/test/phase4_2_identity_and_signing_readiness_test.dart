import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Phase 4.2 Production Identity, Signing Readiness & Release-Gate Enforcement Tests', () {

    // ==================== OBJECTIVE A: IDENTITY INVENTORY RETENTION ====================
    group('Application Identity Migration Readiness (Preserved Pending Owner Approval)', () {
      test('Android namespace and applicationId remain com.example.mobile_app', () {
        final gradleFile = File('android/app/build.gradle.kts');
        expect(gradleFile.existsSync(), isTrue);
        final content = gradleFile.readAsStringSync();
        expect(content, contains('namespace = "com.example.mobile_app"'));
        expect(content, contains('applicationId = "com.example.mobile_app"'));
      });

      test('MainActivity.kt package declaration matches current package name', () {
        final activityFile = File('android/app/src/main/kotlin/com/example/mobile_app/MainActivity.kt');
        expect(activityFile.existsSync(), isTrue);
        final content = activityFile.readAsStringSync();
        expect(content, contains('package com.example.mobile_app'));
      });

      test('google-services.json package name matches current package name', () {
        final gservicesFile = File('android/app/google-services.json');
        expect(gservicesFile.existsSync(), isTrue);
        final content = gservicesFile.readAsStringSync();
        expect(content, contains('"package_name": "com.example.mobile_app"'));
      });

      test('OpenStreetMap TileLayer userAgentPackageName matches current package', () {
        final mapFile = File('lib/features/map/screens/tactical_gis_map_screen.dart');
        expect(mapFile.existsSync(), isTrue);
        final content = mapFile.readAsStringSync();
        expect(content, contains("userAgentPackageName: 'com.example.mobile_app'"));
      });

      test('firebase_options.dart Android client ID matches google-services.json', () {
        final optionsFile = File('lib/firebase_options.dart');
        expect(optionsFile.existsSync(), isTrue);
        final content = optionsFile.readAsStringSync();
        expect(content, contains("appId: '1:769859517248:android:e0af0870c16a036e0598a5'"));
      });
    });

    // ==================== OBJECTIVE B & C: SIGNING GATE & ARTIFACT SAFETY ====================
    group('Signing Readiness & Release-Gate Safeguards', () {
      test('android/app/build.gradle.kts includes release-signing gate warning banner', () {
        final gradleFile = File('android/app/build.gradle.kts');
        final content = gradleFile.readAsStringSync();
        expect(content, contains('[RELEASE SIGNING GATE]'));
        expect(content, contains('DO NOT DISTRIBUTE THIS ARTIFACT AS A PRODUCTION RELEASE'));
        expect(content, contains('signingConfigs.getByName("release")'));
        expect(content, contains('signingConfigs.getByName("debug")'));
      });

      test('Sanitized key.properties.example template exists without hardcoded secrets', () {
        final templateFile = File('android/key.properties.example');
        expect(templateFile.existsSync(), isTrue);
        final content = templateFile.readAsStringSync();
        expect(content, contains('keyAlias=uploadKey'));
        expect(content, contains('storeFile=../upload-keystore.jks'));
        expect(content, contains('REPLACE_WITH_YOUR_KEY_PASSWORD'));
        expect(content, contains('REPLACE_WITH_YOUR_STORE_PASSWORD'));
      });

      test('Release artifact verification tool exists and audits signing certificate', () {
        final scriptFile = File('scripts/verify_release_artifact.ps1');
        expect(scriptFile.existsSync(), isTrue);
        final content = scriptFile.readAsStringSync();
        expect(content, contains('apksigner.bat'));
        expect(content, contains('CN=Android Debug'));
        expect(content, contains('NOT PRODUCTION-READY'));
      });
    });

    // ==================== OBJECTIVE D: SECRET & CONFIGURATION HYGIENE ====================
    group('Secret Hygiene & Protected Files', () {
      test('.gitignore excludes key.properties, keystores, and environment files', () {
        final gitignore = File('.gitignore');
        expect(gitignore.existsSync(), isTrue);
        final content = gitignore.readAsStringSync();
        expect(content, contains('key.properties'));
        expect(content, contains('*.keystore'));
        expect(content, contains('*.jks'));
        expect(content, contains('.env'));
      });

      test('Production key.properties and keystore files are not present in repository', () {
        final prodKeyProps = File('android/key.properties');
        final rootKeyProps = File('key.properties');
        expect(prodKeyProps.existsSync(), isFalse);
        expect(rootKeyProps.existsSync(), isFalse);
      });
    });
  });
}
