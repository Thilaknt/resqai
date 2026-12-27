import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter/material.dart';
import 'dart:io' show Platform, InternetAddress, SocketException;
import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;
import 'package:flutter_dotenv/flutter_dotenv.dart';

import '../models/alert_model.dart';
import '../models/user_model.dart';
import '../models/shelter_model.dart';
import '../models/disaster_alert_model.dart';
import '../models/weather_model.dart';
import '../models/risk_zone_model.dart';
import '../models/damage_assessment_model.dart';
import '../models/relief_request_model.dart';
import '../models/recovery_task_model.dart';
import '../models/volunteer_model.dart';
import '../models/assignment_model.dart';
import '../models/incident_report_model.dart';
import '../models/gis_overview_model.dart';
import 'local_storage_service.dart';

class ApiService {
  // ==================== BACKEND CONFIGURATION ====================
  
  /// Compile-time environment defines (injected via --dart-define)
  static const String _defineExpressUrl = String.fromEnvironment('EXPRESS_API_URL');
  static const String _defineSihUrl = String.fromEnvironment('SIH_API_URL');
  static const bool _defineAllowLanHttp = bool.fromEnvironment('ALLOW_LAN_HTTP', defaultValue: false);

  /// Runtime custom URLs override (e.g., set from in-app settings or loaded from local storage)
  static String? _runtimeExpressUrl;
  static String? _runtimeSihUrl;
  static bool? _runtimeAllowLanHttp;

  /// Configure runtime custom URLs (for physical device testing on local LAN)
  static void setCustomUrls({String? expressUrl, String? sihUrl, bool? allowLanHttp}) {
    if (expressUrl != null) {
      _runtimeExpressUrl = expressUrl.trim().isEmpty ? null : expressUrl.trim();
    }
    if (sihUrl != null) {
      _runtimeSihUrl = sihUrl.trim().isEmpty ? null : sihUrl.trim();
    }
    if (allowLanHttp != null) {
      _runtimeAllowLanHttp = allowLanHttp;
    }
    debugPrint('🔧 ApiService custom URLs updated: express=$_runtimeExpressUrl, sih=$_runtimeSihUrl, allowLan=$_runtimeAllowLanHttp');
  }

  /// Clear runtime custom URLs and restore compile-time/dotenv defaults
  static void clearCustomUrls() {
    _runtimeExpressUrl = null;
    _runtimeSihUrl = null;
    _runtimeAllowLanHttp = null;
    debugPrint('🧹 ApiService custom URLs cleared');
  }

  /// Whether LAN HTTP traffic is permitted (compile-time define, runtime override, or dotenv)
  static bool get allowLanHttp {
    if (_runtimeAllowLanHttp != null) return _runtimeAllowLanHttp!;
    if (_defineAllowLanHttp) return true;
    try {
      if (dotenv.isInitialized) {
        final val = dotenv.env['ALLOW_LAN_HTTP']?.trim().toLowerCase();
        if (val == 'true' || val == '1' || val == 'yes') return true;
      }
    } catch (_) {}
    return false;
  }

  /// Safe diagnostic report of active backend configuration without leaking sensitive keys
  static Map<String, dynamic> getConfigurationDiagnostics() {
    String maskUrl(String? url) {
      if (url == null || url.isEmpty) return 'NOT_CONFIGURED';
      try {
        final uri = Uri.parse(url);
        final host = uri.host;
        final port = uri.hasPort ? ':${uri.port}' : '';
        return '${uri.scheme}://$host$port${uri.path}';
      } catch (_) {
        return 'INVALID_URL';
      }
    }

    String expressResolved = 'UNRESOLVED';
    String? expressError;
    try {
      expressResolved = maskUrl(resolveExpressUrl());
    } catch (e) {
      expressError = e.toString();
    }

    String sihResolved = 'UNRESOLVED';
    String? sihError;
    try {
      sihResolved = maskUrl(resolveSihUrl());
    } catch (e) {
      sihError = e.toString();
    }

    return {
      'releaseMode': kReleaseMode,
      'allowLanHttp': allowLanHttp,
      'expressApiUrl': expressResolved,
      'expressError': expressError,
      'sihApiUrl': sihResolved,
      'sihError': sihError,
      'hasRuntimeOverride': _runtimeExpressUrl != null || _runtimeSihUrl != null,
      'dotenvLoaded': dotenv.isInitialized,
    };
  }

  /// Configured Express API URL (runtime override, compile-time define, or runtime dotenv)
  static String? get _configuredExpressUrl {
    if (_runtimeExpressUrl != null && _runtimeExpressUrl!.isNotEmpty) return _runtimeExpressUrl;
    if (_defineExpressUrl.isNotEmpty) return _defineExpressUrl;
    try {
      if (dotenv.isInitialized) {
        final envUrl = dotenv.env['EXPRESS_API_URL'];
        if (envUrl != null && envUrl.isNotEmpty) return envUrl;
      }
    } catch (_) {}
    return null;
  }

  /// Configured SIH/FastAPI URL (runtime override, compile-time define, or runtime dotenv)
  static String? get _configuredSihUrl {
    if (_runtimeSihUrl != null && _runtimeSihUrl!.isNotEmpty) return _runtimeSihUrl;
    if (_defineSihUrl.isNotEmpty) return _defineSihUrl;
    try {
      if (dotenv.isInitialized) {
        final envUrl = dotenv.env['SIH_API_URL'];
        if (envUrl != null && envUrl.isNotEmpty) return envUrl;
      }
    } catch (_) {}
    return null;
  }

  /// Normalizes a raw backend base URL to ensure clean route construction:
  /// 1. Trims whitespace.
  /// 2. Strips all trailing slashes.
  /// 3. Collapses accidental duplicate `/api/api` paths.
  /// 4. Ensures the URL concludes with `/api` so downstream endpoint concatenation
  ///    (e.g. '$baseUrl/alerts', '$sihBaseUrl/shelters') precisely matches backend route contracts.
  static String normalizeApiBaseUrl(String rawUrl) {
    var trimmed = rawUrl.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    while (trimmed.endsWith('/api/api')) {
      trimmed = trimmed.substring(0, trimmed.length - 4);
    }
    if (!trimmed.endsWith('/api')) {
      trimmed = '$trimmed/api';
    }
    return trimmed;
  }

  /// Resolves the effective Express base URL with explicit release mode parameter (defaults to kReleaseMode).
  static String resolveExpressUrl({bool releaseMode = kReleaseMode, String? customUrl, bool? allowLan}) {
    final configured = customUrl ?? _configuredExpressUrl;
    final permitLan = allowLan ?? allowLanHttp;
    if (configured != null && configured.trim().isNotEmpty) {
      if (releaseMode) {
        final isValidProd = isValidProductionUrl(configured);
        final isValidLan = permitLan && isLanOrLocalUrl(configured);
        if (!isValidProd && !isValidLan) {
          throw const BackendConfigurationException(
            'Express',
            'Release mode requires a valid HTTPS EXPRESS_API_URL (or --dart-define=ALLOW_LAN_HTTP=true for private LAN testing). Configured value failed validation.',
          );
        }
      }
      return normalizeApiBaseUrl(configured);
    }

    if (releaseMode) {
      throw const BackendConfigurationException(
        'Express',
        'Release mode requires explicit EXPRESS_API_URL (--dart-define=EXPRESS_API_URL=https://...). Fallback to development host is prohibited.',
      );
    }

    if (kIsWeb) return 'http://localhost:3000/api';
    if (Platform.isAndroid) return 'http://10.0.2.2:3000/api';
    return 'http://localhost:3000/api';
  }

  /// Resolves the effective FastAPI/SIH base URL with explicit release mode parameter (defaults to kReleaseMode).
  static String resolveSihUrl({bool releaseMode = kReleaseMode, String? customUrl, bool? allowLan}) {
    final configured = customUrl ?? _configuredSihUrl;
    final permitLan = allowLan ?? allowLanHttp;
    if (configured != null && configured.trim().isNotEmpty) {
      if (releaseMode) {
        final isValidProd = isValidProductionUrl(configured);
        final isValidLan = permitLan && isLanOrLocalUrl(configured);
        if (!isValidProd && !isValidLan) {
          throw const BackendConfigurationException(
            'FastAPI/SIH',
            'Release mode requires a valid HTTPS SIH_API_URL (or --dart-define=ALLOW_LAN_HTTP=true for private LAN testing). Configured value failed validation.',
          );
        }
      }
      return normalizeApiBaseUrl(configured);
    }

    if (releaseMode) {
      throw const BackendConfigurationException(
        'FastAPI/SIH',
        'Release mode requires explicit SIH_API_URL (--dart-define=SIH_API_URL=https://...). Fallback to development host is prohibited.',
      );
    }

    if (kIsWeb) return 'http://localhost:8000/api';
    if (Platform.isAndroid) return 'http://10.0.2.2:8000/api';
    return 'http://localhost:8000/api';
  }

  /// Base URL for the Primary Authoritative ResQ AI Backend (Express)
  static String get baseUrl => resolveExpressUrl();

  /// Legacy secondary URL alias. Defaults to [baseUrl] when SIH_API_URL is not
  /// explicitly configured so ResQ AI runs independently without FastAPI/SIH.
  static String get sihBaseUrl {
    if (_configuredSihUrl != null && _configuredSihUrl!.trim().isNotEmpty) {
      return resolveSihUrl();
    }
    return baseUrl;
  }

  /// Active probe for true backend reachability (probes Express /health endpoint)
  /// Crucial for Phase 5.6: Detects actual backend reachability rather than relying
  /// only on the device's Wi-Fi or mobile-data interface indicator.
  static Future<bool> isBackendReachable({Duration timeout = const Duration(seconds: 2)}) async {
    try {
      final healthUri = Uri.parse(baseUrl.replaceAll('/api', '/health'));
      final response = await http.get(healthUri).timeout(timeout);
      return response.statusCode == 200;
    } catch (_) {
      if (sihBaseUrl != baseUrl) {
        try {
          final sihHealthUri = Uri.parse(sihBaseUrl.replaceAll('/api', '/docs'));
          final response = await http.get(sihHealthUri).timeout(timeout);
          return response.statusCode == 200;
        } catch (_) {}
      }
      return false;
    }
  }

  /// Robust check for private IPv4/IPv6, link-local, loopbacks, and local hostnames.
  static bool _isPrivateOrLoopbackHost(String host) {
    final lower = host.toLowerCase().replaceAll('[', '').replaceAll(']', '');
    if (lower == 'localhost' ||
        lower.endsWith('.local') ||
        lower.endsWith('.internal') ||
        lower.endsWith('.lan')) {
      return true;
    }
    // IPv6 loopback (::1) or link-local (fe80::/10)
    if (lower == '::1' || lower == '0:0:0:0:0:0:0:1' || lower.startsWith('fe80:')) {
      return true;
    }
    // Android emulator virtual bridge
    if (lower == '10.0.2.2') {
      return true;
    }
    // IPv4 Address analysis
    final ipv4Parts = lower.split('.');
    if (ipv4Parts.length == 4) {
      final octets = ipv4Parts.map((p) => int.tryParse(p)).toList();
      if (octets.every((o) => o != null && o >= 0 && o <= 255)) {
        final o1 = octets[0]!;
        final o2 = octets[1]!;
        // 127.0.0.0/8 (Loopback block)
        if (o1 == 127) return true;
        // 10.0.0.0/8 (RFC 1918 Private)
        if (o1 == 10) return true;
        // 172.16.0.0/12 (RFC 1918 Private: 172.16.0.0 - 172.31.255.255)
        if (o1 == 172 && o2 >= 16 && o2 <= 31) return true;
        // 192.168.0.0/16 (RFC 1918 Private)
        if (o1 == 192 && o2 == 168) return true;
        // 169.254.0.0/16 (Link-Local / APIPA)
        if (o1 == 169 && o2 == 254) return true;
        // 0.0.0.0/8 (Broadcast/This host)
        if (o1 == 0) return true;
      }
    }
    return false;
  }

  /// Validates whether a candidate URL string is a valid, secure production HTTPS endpoint.
  static bool isValidProductionUrl(String? url) {
    if (url == null || url.trim().isEmpty) return false;
    final trimmed = url.trim();
    try {
      final uri = Uri.parse(trimmed);
      // 1. Must enforce strict TLS HTTPS scheme
      if (!uri.hasScheme || uri.scheme.toLowerCase() != 'https') return false;
      // 2. Must possess valid authority and non-empty hostname
      if (!uri.hasAuthority || uri.host.isEmpty) return false;
      // 3. Must not embed user credentials (user:pass@...)
      if (uri.userInfo.isNotEmpty) return false;
      // 4. Must not target private IP spaces, link-locals, or loopbacks
      if (_isPrivateOrLoopbackHost(uri.host)) return false;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Validates whether a candidate URL string is an authorized private LAN or loopback development address.
  static bool isLanOrLocalUrl(String? url) {
    if (url == null || url.trim().isEmpty) return false;
    final trimmed = url.trim();
    try {
      final uri = Uri.parse(trimmed);
      if (!uri.hasScheme || (uri.scheme.toLowerCase() != 'http' && uri.scheme.toLowerCase() != 'https')) {
        return false;
      }
      if (!uri.hasAuthority || uri.host.isEmpty) return false;
      if (uri.userInfo.isNotEmpty) return false;
      return _isPrivateOrLoopbackHost(uri.host);
    } catch (_) {
      return false;
    }
  }

  /// Returns whether production backend URL has been explicitly configured with HTTPS.
  /// SIH_API_URL is optional; if omitted, all operational routes use EXPRESS_API_URL.
  static bool get isProductionConfigured {
    final expressUrl = _configuredExpressUrl;
    final sihUrl = _configuredSihUrl;
    if (!isValidProductionUrl(expressUrl)) return false;
    if (sihUrl != null && sihUrl.trim().isNotEmpty) {
      return isValidProductionUrl(sihUrl);
    }
    return true;
  }

  /// Verifies if current active endpoints use unencrypted cleartext HTTP.
  static bool get isCleartextEndpoint {
    return baseUrl.startsWith('http://') || sihBaseUrl.startsWith('http://');
  }

  /// Production validation audit report.
  static Map<String, dynamic> auditBackendConfiguration({bool releaseMode = kReleaseMode}) {
    String expressStr;
    try {
      expressStr = resolveExpressUrl(releaseMode: releaseMode);
    } on BackendConfigurationException catch (e) {
      expressStr = 'UNCONFIGURED (${e.message})';
    } catch (e) {
      expressStr = 'ERROR ($e)';
    }

    String sihStr;
    try {
      sihStr = resolveSihUrl(releaseMode: releaseMode);
    } on BackendConfigurationException catch (e) {
      sihStr = 'UNCONFIGURED (${e.message})';
    } catch (e) {
      sihStr = 'ERROR ($e)';
    }

    final isProd = isProductionConfigured;
    final isCleartext = expressStr.startsWith('http://') || sihStr.startsWith('http://');
    final isLoopback = expressStr.contains('10.0.2.2') ||
        expressStr.contains('localhost') ||
        expressStr.contains('127.0.0.1');

    return {
      'expressUrl': expressStr,
      'sihUrl': sihStr,
      'isProductionConfigured': isProd,
      'isCleartextEndpoint': isCleartext,
      'isLoopbackOrEmulator': isLoopback,
      'compileTimeExpressConfigured': _defineExpressUrl.isNotEmpty,
      'compileTimeSihConfigured': _defineSihUrl.isNotEmpty,
      'expressValidHttps': isValidProductionUrl(_configuredExpressUrl),
      'sihValidHttps': isValidProductionUrl(_configuredSihUrl),
      'status': isProd
          ? 'PRODUCTION_READY'
          : (isLoopback ? 'DEVELOPMENT_FALLBACK' : 'UNSECURED_OR_UNCONFIGURED'),
    };
  }

  // ==================== SERVICE HEALTH CONTRACTS ====================

  /// Check health status of Express backend (GET /health on root)
  static Future<Map<String, dynamic>?> checkExpressHealth({Duration timeout = const Duration(seconds: 10)}) async {
    try {
      final rootUrl = baseUrl.endsWith('/api') ? baseUrl.substring(0, baseUrl.length - 4) : baseUrl;
      final response = await http.get(Uri.parse('$rootUrl/health')).timeout(timeout);
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('⚠️ Express health check error: $e');
    }
    return null;
  }

  /// Check health status of FastAPI/SIH backend (GET /health on /api prefix: /api/health)
  static Future<Map<String, dynamic>?> checkFastApiHealth({Duration timeout = const Duration(seconds: 10)}) async {
    try {
      final response = await http.get(Uri.parse('$sihBaseUrl/health')).timeout(timeout);
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('⚠️ FastAPI health check error: $e');
    }
    return null;
  }

  /// Performs granular network & backend diagnostics distinguishing:
  /// - Device has no network (Wi-Fi/Cellular off)
  /// - Internet unavailable (LAN connected, WAN down)
  /// - Cleartext policy blocked (Android network security config)
  /// - Express backend unreachable (server down, wrong IP, or Windows Firewall)
  /// - FastAPI backend unreachable (server down, wrong IP, or Windows Firewall)
  /// - Request timed out
  /// - Authentication failed (401/403)
  /// - Server internal error (500)
  static Future<BackendDiagnosticReport> diagnoseConnectivity({
    Duration timeout = const Duration(seconds: 5),
    String? expressUrl,
    String? sihUrl,
  }) async {
    final effectiveExpressUrl = expressUrl ?? baseUrl;
    final effectiveSihUrl = sihUrl ?? sihBaseUrl;

    bool deviceNetworkAvailable = true;
    bool internetReachable = true;

    // 1. Probe general internet / socket connectivity (via DNS lookup)
    if (!kIsWeb) {
      try {
        final lookup = await InternetAddress.lookup('google.com')
            .timeout(const Duration(seconds: 3));
        internetReachable = lookup.isNotEmpty && lookup[0].rawAddress.isNotEmpty;
      } on SocketException catch (e) {
        final msg = e.message.toLowerCase();
        if (msg.contains('network is unreachable') || msg.contains('no address associated')) {
          deviceNetworkAvailable = false;
        }
        internetReachable = false;
      } catch (_) {
        internetReachable = false;
      }
    }

    // 2. Probe Express backend (/health)
    bool expressHealthy = false;
    int? expressStatusCode;
    String? expressError;
    bool cleartextBlocked = false;
    bool timedOut = false;

    try {
      final rootUrl = effectiveExpressUrl.endsWith('/api')
          ? effectiveExpressUrl.substring(0, effectiveExpressUrl.length - 4)
          : effectiveExpressUrl;
      final res = await http.get(Uri.parse('$rootUrl/health')).timeout(timeout);
      expressStatusCode = res.statusCode;
      if (res.statusCode == 200) {
        expressHealthy = true;
      } else {
        expressError = 'HTTP ${res.statusCode}: ${res.body.length > 80 ? res.body.substring(0, 80) : res.body}';
      }
    } catch (e) {
      final errStr = e.toString();
      expressError = errStr;
      if (errStr.toLowerCase().contains('timeout')) {
        timedOut = true;
      }
      if (errStr.contains('Cleartext HTTP traffic') || errStr.contains('CLEARTEXT') || errStr.contains('Cleartext')) {
        cleartextBlocked = true;
      }
    }

    // 3. Probe FastAPI backend (/health)
    bool fastApiHealthy = false;
    int? fastApiStatusCode;
    String? fastApiError;

    try {
      final res = await http.get(Uri.parse('$effectiveSihUrl/health')).timeout(timeout);
      fastApiStatusCode = res.statusCode;
      if (res.statusCode == 200) {
        fastApiHealthy = true;
      } else {
        fastApiError = 'HTTP ${res.statusCode}: ${res.body.length > 80 ? res.body.substring(0, 80) : res.body}';
      }
    } catch (e) {
      final errStr = e.toString();
      fastApiError = errStr;
      if (errStr.toLowerCase().contains('timeout')) {
        timedOut = true;
      }
      if (errStr.contains('Cleartext HTTP traffic') || errStr.contains('CLEARTEXT') || errStr.contains('Cleartext')) {
        cleartextBlocked = true;
      }
    }

    // 4. Synthesize diagnostic categorization
    ConnectivityDiagnosticResult status;
    String msg;
    String action;

    if (expressHealthy && fastApiHealthy) {
      status = ConnectivityDiagnosticResult.allHealthy;
      msg = 'All backend services (Express & FastAPI) are healthy and reachable.';
      action = 'System operational.';
    } else if (cleartextBlocked) {
      status = ConnectivityDiagnosticResult.cleartextPolicyBlocked;
      msg = 'Android Network Security Policy blocked cleartext HTTP traffic to local address.';
      action = 'Ensure target IP is declared in network_security_config.xml or use an HTTPS endpoint.';
    } else if (!deviceNetworkAvailable) {
      status = ConnectivityDiagnosticResult.deviceOffline;
      msg = 'Device has no network interface available (Wi-Fi and mobile data disconnected).';
      action = 'Connect the physical phone to Wi-Fi or cellular network.';
    } else if (!expressHealthy && !fastApiHealthy) {
      if (timedOut) {
        status = ConnectivityDiagnosticResult.timeout;
        msg = 'Connection to backend services timed out. Hosts did not respond within ${timeout.inSeconds}s.';
        action = 'Verify workstation LAN IP ($effectiveExpressUrl) is correct and Windows Firewall permits ports 3000 & 8000.';
      } else {
        status = ConnectivityDiagnosticResult.bothBackendsUnreachable;
        msg = 'Device has network, but neither Express ($effectiveExpressUrl) nor FastAPI ($effectiveSihUrl) responded.';
        action = 'Verify backend processes are running on workstation and bound to 0.0.0.0 on the same Wi-Fi subnet.';
      }
    } else if (!expressHealthy) {
      status = ConnectivityDiagnosticResult.expressUnreachable;
      msg = 'FastAPI engine is reachable, but Primary Express backend ($effectiveExpressUrl) is unreachable.';
      action = 'Start Express server on workstation (node server.js) and verify port 3000 firewall rule.';
    } else {
      status = ConnectivityDiagnosticResult.fastApiUnreachable;
      msg = 'Express backend is healthy, but SIH FastAPI engine ($effectiveSihUrl) is unreachable.';
      action = 'Start FastAPI service on workstation (uvicorn main:app --host 0.0.0.0 --port 8000).';
    }

    return BackendDiagnosticReport(
      overallStatus: status,
      deviceNetworkAvailable: deviceNetworkAvailable,
      internetReachable: internetReachable,
      expressHealthy: expressHealthy,
      expressStatusCode: expressStatusCode,
      expressError: expressError,
      fastApiHealthy: fastApiHealthy,
      fastApiStatusCode: fastApiStatusCode,
      fastApiError: fastApiError,
      activeExpressUrl: effectiveExpressUrl,
      activeSihUrl: effectiveSihUrl,
      diagnosticMessage: msg,
      recommendedAction: action,
      timestamp: DateTime.now(),
    );
  }
  
  // Headers for requests
  static Map<String, String> _getHeaders({String? token, String? idempotencyKey}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    if (token != null) {
      headers['Authorization'] = 'Bearer $token';
    }
    if (idempotencyKey != null) {
      headers['Idempotency-Key'] = idempotencyKey;
      headers['X-Client-Incident-Id'] = idempotencyKey;
    }
    return headers;
  }

  // ==================== PRIMARY EMERGENCY / SOS API (EXPRESS) ====================

  /// Send an emergency alert to Express backend
  static Future<AlertModel?> sendAlert({
    required String userId,
    required String triggerType,
    required String message,
    required double latitude,
    required double longitude,
    String? token,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/alerts'),
        headers: _getHeaders(token: token),
        body: jsonEncode({
          'userId': userId,
          'triggerType': triggerType,
          'message': message,
          'latitude': latitude,
          'longitude': longitude,
          'status': 'pending',
          'severity': 5,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        }),
      ).timeout(
        const Duration(seconds: 15),
        onTimeout: () => throw TimeoutException('Alert submission timeout'),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return AlertModel(
          id: data['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
          userId: userId,
          triggerType: triggerType,
          message: message,
          latitude: latitude,
          longitude: longitude,
          status: data['status'] ?? 'pending',
          createdAt: DateTime.now(),
          synced: true,
        );
      } else {
        debugPrint('❌ Alert send failed: ${response.statusCode} - ${response.body}');
        return null;
      }
    } catch (e) {
      debugPrint('❌ Alert send error: $e');
      return null;
    }
  }

  /// Get active alerts for a user
  static Future<List<AlertModel>> getAlerts({
    required String userId,
    String? token,
    String status = 'active',
  }) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/alerts?userId=$userId&status=$status'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data
            .map((item) => AlertModel.fromMap(item, item['id'] ?? ''))
            .toList();
      } else {
        debugPrint('❌ Get alerts failed: ${response.statusCode}');
        return [];
      }
    } catch (e) {
      debugPrint('❌ Get alerts error: $e');
      return [];
    }
  }

  /// Update alert status
  static Future<bool> updateAlertStatus({
    required String alertId,
    required String status,
    String? responderId,
    String? token,
  }) async {
    try {
        final updatePayload = <String, dynamic>{
          'status': status,
          'updatedAt': DateTime.now().toUtc().toIso8601String(),
        };
        if (responderId != null) updatePayload['responderId'] = responderId;

        final response = await http.patch(
          Uri.parse('$baseUrl/alerts/$alertId'),
          headers: _getHeaders(token: token),
          body: jsonEncode(updatePayload),
        ).timeout(const Duration(seconds: 10));

      return response.statusCode == 200 || response.statusCode == 204;
    } catch (e) {
      debugPrint('❌ Update alert error: $e');
      return false;
    }
  }

  /// Cancel an alert
  static Future<bool> cancelAlert({
    required String alertId,
    String? reason,
    String? token,
  }) async {
    try {
      final response = await http.patch(
        Uri.parse('$baseUrl/alerts/$alertId'),
        headers: _getHeaders(token: token),
        body: jsonEncode({
          'status': 'cancelled',
          'reason': reason,
          'resolvedAt': DateTime.now().toUtc().toIso8601String(),
        }),
      ).timeout(const Duration(seconds: 10));

      return response.statusCode == 200 || response.statusCode == 204;
    } catch (e) {
      debugPrint('❌ Cancel alert error: $e');
      return false;
    }
  }

  /// Get nearby alerts for responders
  static Future<List<AlertModel>> getNearbyAlerts({
    required double latitude,
    required double longitude,
    double radiusKm = 10,
    String? token,
  }) async {
    try {
      final response = await http.get(
        Uri.parse(
          '$baseUrl/alerts/nearby?lat=$latitude&lng=$longitude&radius=$radiusKm',
        ),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data
            .map((item) => AlertModel.fromMap(item, item['id'] ?? ''))
            .toList();
      }
      return [];
    } catch (e) {
      debugPrint('❌ Get nearby alerts error: $e');
      return [];
    }
  }

  /// Accept an alert as responder
  static Future<bool> acceptAlert({
    required String alertId,
    required String responderId,
    String? token,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/alerts/$alertId/accept'),
        headers: _getHeaders(token: token),
        body: jsonEncode({'responderId': responderId}),
      ).timeout(const Duration(seconds: 10));

      return response.statusCode == 200 || response.statusCode == 204;
    } catch (e) {
      debugPrint('❌ Accept alert error: $e');
      return false;
    }
  }

  /// Create or update user profile
  static Future<UserModel?> upsertUser({
    required String userId,
    required Map<String, dynamic> userData,
    String? token,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/user'),
        headers: _getHeaders(token: token),
        body: jsonEncode({
          'id': userId,
          ...userData,
        }),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return UserModel.fromMap(data, userId);
      }
      return null;
    } catch (e) {
      debugPrint('❌ Upsert user error: $e');
      return null;
    }
  }

  /// Last authentication diagnostic message distinguishing network/DNS/timeout vs HTTP 401/403/500
  static String? lastAuthError;

  /// Authenticate against Primary Backend (POST /api/auth/login) with SIH fallback
  static Future<Map<String, dynamic>?> login({
    required String email,
    required String password,
  }) async {
    lastAuthError = null;
    final endpoints = <String>['$baseUrl/auth/login'];
    if (sihBaseUrl != baseUrl) {
      endpoints.add('$sihBaseUrl/auth/login');
    }
    for (final ep in endpoints) {
      try {
        final response = await http.post(
          Uri.parse(ep),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email.trim(),
            'password': password,
          }),
        ).timeout(const Duration(seconds: 10));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          if (data is Map<String, dynamic> && data['access_token'] != null) {
            lastAuthError = null;
            return data;
          }
          lastAuthError = 'Invalid auth response format from $ep';
        } else {
          lastAuthError = 'HTTP ${response.statusCode} at $ep: ${response.body}';
          debugPrint('⚠️ Login failed at $ep (${response.statusCode}): ${response.body}');
        }
      } on SocketException catch (e) {
        lastAuthError = 'Network/DNS error reaching $ep: ${e.message}';
        debugPrint('❌ Login SocketException at $ep: $e');
      } catch (e) {
        lastAuthError = 'Auth request error at $ep: $e';
        debugPrint('❌ Login error at $ep: $e');
      }
    }
    return null;
  }

  /// Get user profile
  static Future<UserModel?> getUserProfile({
    required String userId,
    String? token,
  }) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/user/$userId'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return UserModel.fromMap(data, userId);
      }
      return null;
    } catch (e) {
      debugPrint('❌ Get user error: $e');
      return null;
    }
  }

  /// Update user location
  static Future<bool> updateLocation({
    required String userId,
    required double latitude,
    required double longitude,
    String? token,
  }) async {
    try {
      final response = await http.patch(
        Uri.parse('$baseUrl/user/$userId/location'),
        headers: _getHeaders(token: token),
        body: jsonEncode({
          'latitude': latitude,
          'longitude': longitude,
          'lastSeenAt': DateTime.now().toUtc().toIso8601String(),
        }),
      ).timeout(const Duration(seconds: 10));

      return response.statusCode == 200 || response.statusCode == 204;
    } catch (e) {
      debugPrint('❌ Update location error: $e');
      return false;
    }
  }

  // ==================== SIH DISASTER INTELLIGENCE FOUNDATION ====================

  /// Fetch Evacuation Shelters with Pre-positioned Resources
  static Future<List<ShelterModel>> getShelters({String? token}) async {
    try {
      http.Response response = await http.get(
        Uri.parse('$sihBaseUrl/shelters'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode == 404) {
        response = await http.get(
          Uri.parse('$sihBaseUrl/shelters/shelters'),
          headers: _getHeaders(token: token),
        ).timeout(const Duration(seconds: 6));
      }

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        final shelters = data.map((item) => ShelterModel.fromMap(item)).toList();
        await LocalStorageService.cacheData('shelters', data);
        await LocalStorageService.cacheData('shelters_last_updated', DateTime.now().toIso8601String());
        return shelters;
      }
    } catch (e) {
      debugPrint('⚠️ Fetch shelters network error, reading cache: $e');
    }
    
    // Fallback to cache
    final cached = await LocalStorageService.getCachedData('shelters');
    if (cached is List) {
      return cached.map((item) => ShelterModel.fromMap(item)).toList();
    }
    return [];
  }

  /// Fetch Open-Meteo Weather Intelligence for given coordinates
  static Future<WeatherModel?> getWeather({
    required double latitude,
    required double longitude,
    String? token,
  }) async {
    try {
      final response = await http.get(
        Uri.parse('$sihBaseUrl/weather/current?lat=$latitude&lon=$longitude'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        await LocalStorageService.cacheData('weather', data);
        await LocalStorageService.cacheData('weather_last_updated', DateTime.now().toIso8601String());
        return WeatherModel.fromMap(data);
      }
    } catch (e) {
      debugPrint('⚠️ Fetch weather network error, reading cache: $e');
    }

    final cached = await LocalStorageService.getCachedData('weather');
    if (cached is Map<String, dynamic>) {
      return WeatherModel.fromMap(cached);
    }
    return null;
  }

  /// Fetch Official Alerts & SACHET / CAP Alerts
  static Future<List<DisasterAlertModel>> getDisasterAlerts({String? token}) async {
    try {
      final internalFuture = http.get(
        Uri.parse('$sihBaseUrl/alerts'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 6));

      final externalFuture = http.get(
        Uri.parse('$sihBaseUrl/alerts/external-sachet'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 6));

      final responses = await Future.wait([internalFuture, externalFuture]);
      final List<DisasterAlertModel> alerts = [];

      if (responses[0].statusCode == 200) {
        final List<dynamic> internalList = jsonDecode(responses[0].body);
        alerts.addAll(internalList.map((item) => DisasterAlertModel.fromMap(item)));
      }

      if (responses[1].statusCode == 200) {
        final List<dynamic> externalList = jsonDecode(responses[1].body);
        alerts.addAll(externalList.map((item) => DisasterAlertModel.fromMap(item)));
      }

      if (alerts.isNotEmpty) {
        await LocalStorageService.cacheData('disaster_alerts', alerts.map((a) => a.toMap()).toList());
        await LocalStorageService.cacheData('disaster_alerts_last_updated', DateTime.now().toIso8601String());
        return alerts;
      }
    } catch (e) {
      debugPrint('⚠️ Fetch disaster alerts error, reading cache: $e');
    }

    final cached = await LocalStorageService.getCachedData('disaster_alerts');
    if (cached is List) {
      return cached.map((item) => DisasterAlertModel.fromMap(item)).toList();
    }
    return [];
  }

  /// Fetch Defined Spatial Risk Zones
  static Future<List<RiskZoneModel>> getRiskZones({String? token}) async {
    try {
      final response = await http.get(
        Uri.parse('$sihBaseUrl/risk-zones'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        final zones = data.map((item) => RiskZoneModel.fromMap(item)).toList();
        await LocalStorageService.cacheData('risk_zones', data);
        await LocalStorageService.cacheData('risk_zones_last_updated', DateTime.now().toIso8601String());
        return zones;
      }
    } catch (e) {
      debugPrint('⚠️ Fetch risk zones error, reading cache: $e');
    }

    final cached = await LocalStorageService.getCachedData('risk_zones');
    if (cached is List) {
      return cached.map((item) => RiskZoneModel.fromMap(item)).toList();
    }
    return [];
  }

  /// Spatial check: query backend to identify active risk zones containing coordinates
  static Future<List<RiskZoneModel>> checkSpatialRisk({
    required double latitude,
    required double longitude,
    String? token,
  }) async {
    try {
      final response = await http.get(
        Uri.parse('$sihBaseUrl/risk-zones/spatial-check?latitude=$latitude&longitude=$longitude'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((item) => RiskZoneModel.fromMap(item)).toList();
      }
    } catch (e) {
      debugPrint('⚠️ Spatial risk check error: $e');
    }
    return [];
  }

  /// Fetch Post-Disaster Damage Assessments
  static Future<List<DamageAssessmentModel>> getDamageAssessments({String? token}) async {
    try {
      final response = await http.get(
        Uri.parse('$sihBaseUrl/damage/assessments'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((item) => DamageAssessmentModel.fromMap(item)).toList();
      }
    } catch (e) {
      debugPrint('⚠️ Fetch damage assessments error: $e');
    }
    return [];
  }

  /// Submit Damage Assessment (with offline queue fallback)
  static Future<bool> submitDamageAssessment(DamageAssessmentModel assessment, {String? token}) async {
    try {
      final response = await http.post(
        Uri.parse('$sihBaseUrl/damage/assessments'),
        headers: _getHeaders(token: token),
        body: jsonEncode(assessment.toMap()),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200 || response.statusCode == 201) {
        return true;
      }
    } catch (e) {
      debugPrint('⚠️ Submit damage assessment network failed, enqueuing offline: $e');
    }
    await LocalStorageService.enqueueOfflineItem(
      type: 'damage_assessment',
      id: assessment.id,
      payload: assessment.toMap(),
    );
    return true;
  }

  /// Fetch Relief Supply Requests
  static Future<List<ReliefRequestModel>> getReliefRequests({String? token}) async {
    try {
      final response = await http.get(
        Uri.parse('$sihBaseUrl/relief/requests'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((item) => ReliefRequestModel.fromMap(item)).toList();
      }
    } catch (e) {
      debugPrint('⚠️ Fetch relief requests error: $e');
    }
    return [];
  }

  /// Submit Relief Supply Request (with offline queue fallback)
  static Future<bool> submitReliefRequest(ReliefRequestModel request, {String? token}) async {
    try {
      final response = await http.post(
        Uri.parse('$sihBaseUrl/relief/requests'),
        headers: _getHeaders(token: token),
        body: jsonEncode(request.toMap()),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200 || response.statusCode == 201) {
        return true;
      }
    } catch (e) {
      debugPrint('⚠️ Submit relief request network failed, enqueuing offline: $e');
    }
    await LocalStorageService.enqueueOfflineItem(
      type: 'relief_request',
      id: request.id,
      payload: request.toMap(),
    );
    return true;
  }

  /// Fetch Infrastructure Recovery Tasks
  static Future<List<RecoveryTaskModel>> getRecoveryTasks({String? token}) async {
    try {
      final response = await http.get(
        Uri.parse('$sihBaseUrl/recovery/tasks'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((item) => RecoveryTaskModel.fromMap(item)).toList();
      }
    } catch (e) {
      debugPrint('⚠️ Fetch recovery tasks error: $e');
    }
    return [];
  }

  /// Update Recovery Task Progress
  static Future<bool> updateRecoveryTaskProgress({
    required String taskId,
    required int progressPercent,
    String? token,
  }) async {
    try {
      final response = await http.patch(
        Uri.parse('$sihBaseUrl/recovery/tasks/$taskId'),
        headers: _getHeaders(token: token),
        body: jsonEncode({'progress_percent': progressPercent}),
      ).timeout(const Duration(seconds: 8));

      return response.statusCode == 200 || response.statusCode == 204;
    } catch (e) {
      debugPrint('⚠️ Update recovery task error: $e');
      return false;
    }
  }

  /// Fetch Volunteer Profiles
  static Future<List<VolunteerModel>> getVolunteers({String? token}) async {
    try {
      final response = await http.get(
        Uri.parse('$sihBaseUrl/volunteers'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((item) => VolunteerModel.fromMap(item)).toList();
      }
    } catch (e) {
      debugPrint('⚠️ Fetch volunteers error: $e');
    }
    return [];
  }

  /// Update Volunteer Availability
  static Future<bool> updateVolunteerAvailability({
    required String volunteerId,
    required bool isAvailable,
    String? token,
  }) async {
    try {
      final response = await http.patch(
        Uri.parse('$sihBaseUrl/volunteers/$volunteerId'),
        headers: _getHeaders(token: token),
        body: jsonEncode({
          'availability_status': isAvailable ? 'AVAILABLE' : 'UNAVAILABLE',
        }),
      ).timeout(const Duration(seconds: 8));

      return response.statusCode == 200 || response.statusCode == 204;
    } catch (e) {
      debugPrint('⚠️ Update volunteer availability error: $e');
      return false;
    }
  }

  // ==================== RESPONDER & VOLUNTEER DISPATCH OPERATIONS ====================

  /// Fetch Dispatched Assignments from unified authoritative backend
  static Future<List<AssignmentModel>> getAssignments({
    String? responderId,
    String? agencyId,
    String? incidentId,
    String? assignmentType,
    String? token,
    bool throwOnError = false,
  }) async {
    final queryParams = <String, String>{};
    if (responderId != null) queryParams['responder_id'] = responderId;
    if (agencyId != null) queryParams['agency_id'] = agencyId;
    if (incidentId != null) queryParams['incident_id'] = incidentId;
    if (assignmentType != null) queryParams['assignment_type'] = assignmentType;

    try {
      final uri = Uri.parse('$baseUrl/assignments').replace(queryParameters: queryParams.isNotEmpty ? queryParams : null);
      final response = await http.get(
        uri,
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        final assignments = data.map((item) => AssignmentModel.fromMap(Map<String, dynamic>.from(item as Map))).toList();

        // Cache successful response for offline resilience
        await LocalStorageService.saveCachedItem(
          'disaster_cache',
          'cache_assignments_${responderId ?? agencyId ?? 'all'}',
          data,
        );
        await LocalStorageService.saveCachedItem(
          'disaster_cache',
          'cache_ts_assignments',
          DateTime.now().toIso8601String(),
        );

        return assignments;
      }
      if (throwOnError) {
        throw ApiException(
          statusCode: response.statusCode,
          message: 'Assignments endpoint returned HTTP ${response.statusCode}',
        );
      }
    } catch (e) {
      debugPrint('⚠️ Fetch assignments network error: $e');
      if (throwOnError) rethrow;
    }

    // Offline cache fallback when throwOnError is false
    try {
      final cached = await LocalStorageService.getCachedItem<List<dynamic>>(
        'disaster_cache',
        'cache_assignments_${responderId ?? agencyId ?? 'all'}',
      );
      if (cached != null) {
        debugPrint('📦 Serving cached assignments');
        return cached.map((item) => AssignmentModel.fromMap(Map<String, dynamic>.from(item))).toList();
      }
    } catch (cacheErr) {
      debugPrint('⚠️ Error retrieving cached assignments: $cacheErr');
    }

    return [];
  }

  /// Get single Assignment by ID
  static Future<AssignmentModel?> getAssignmentById(String assignmentId, {String? token}) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/assignments/$assignmentId'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        return AssignmentModel.fromMap(jsonDecode(response.body));
      }
    } catch (e) {
      debugPrint('⚠️ Fetch assignment by id error: $e');
    }
    return null;
  }

  /// Update Assignment Dispatch Lifecycle Status (PATCH /assignments/{id} with fallback to POST /status)
  static Future<bool> updateAssignmentStatus({
    required String assignmentId,
    required String status,
    String? declineReason,
    String? actorUserId,
    String? token,
  }) async {
    try {
      final body = <String, dynamic>{
        'status': status,
      };
      if (declineReason != null) body['decline_reason'] = declineReason;
      if (actorUserId != null) body['actor_user_id'] = actorUserId;

      final patchResponse = await http.patch(
        Uri.parse('$baseUrl/assignments/$assignmentId'),
        headers: _getHeaders(token: token),
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 10));

      if (patchResponse.statusCode == 200 || patchResponse.statusCode == 204) {
        return true;
      }
      if (patchResponse.statusCode == 409) {
        // Exclusive claim conflict or terminal state
        return false;
      }

      final postResponse = await http.post(
        Uri.parse('$baseUrl/assignments/$assignmentId/status'),
        headers: _getHeaders(token: token),
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 10));

      return postResponse.statusCode == 200 || postResponse.statusCode == 204;
    } catch (e) {
      debugPrint('⚠️ Update assignment status error: $e');
      return false;
    }
  }

  /// Create a new operational assignment (POST /api/assignments)
  static Future<AssignmentModel?> createAssignment({
    required String incidentId,
    String? agencyId,
    String? responderId,
    String? volunteerId,
    String assignmentType = 'PROFESSIONAL',
    String? role = 'First Aid & Evacuation Support',
    double? distanceKm,
    double? matchScore,
    String? notes,
    String? token,
  }) async {
    try {
      final body = <String, dynamic>{
        'incident_id': incidentId,
        'assignment_type': assignmentType,
      };
      if (agencyId != null) body['agency_id'] = agencyId;
      if (responderId != null) body['responder_id'] = responderId;
      if (volunteerId != null) body['volunteer_id'] = volunteerId;
      if (role != null) body['role'] = role;
      if (distanceKm != null) body['distance_km'] = distanceKm;
      if (matchScore != null) body['match_score'] = matchScore;
      if (notes != null) body['notes'] = notes;

      final reqHeaders = _getHeaders(token: token);
      final response = await http.post(
        Uri.parse('$baseUrl/assignments'),
        headers: reqHeaders,
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return AssignmentModel.fromMap(data);
      }
    } catch (e) {
      debugPrint('⚠️ Create assignment network error: $e');
    }
    return null;
  }

  /// Fetch ranked candidate recommendations for an incident (POST /api/matching/recommend)
  static Future<Map<String, dynamic>?> getMatchingRecommendations({
    required String incidentId,
    int maxResults = 5,
    String? token,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/matching/recommend'),
        headers: _getHeaders(token: token),
        body: jsonEncode({
          'incident_id': incidentId,
          'max_results': maxResults,
        }),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('⚠️ Fetch matching recommendations error: $e');
    }
    return null;
  }

  /// Record administrative or dispatch notification (POST /api/notifications)
  static Future<Map<String, dynamic>?> createNotification({
    String? recipientUserId,
    String? agencyId,
    String? incidentId,
    String? assignmentId,
    String channel = 'IN_APP',
    String deliveryStatus = 'DELIVERED',
    String? phoneNumber,
    String? providerMessageId,
    String notificationType = 'INCIDENT_ASSIGNED',
    required String title,
    required String message,
    Map<String, dynamic>? metaData,
    String? token,
  }) async {
    try {
      final body = <String, dynamic>{
        'channel': channel,
        'delivery_status': deliveryStatus,
        'notification_type': notificationType,
        'title': title,
        'message': message,
      };
      if (recipientUserId != null) body['recipient_user_id'] = recipientUserId;
      if (agencyId != null) body['agency_id'] = agencyId;
      if (incidentId != null) body['incident_id'] = incidentId;
      if (assignmentId != null) body['assignment_id'] = assignmentId;
      if (phoneNumber != null) body['phone_number'] = phoneNumber;
      if (providerMessageId != null) body['provider_message_id'] = providerMessageId;
      if (metaData != null) body['meta_data'] = jsonEncode(metaData);

      final response = await http.post(
        Uri.parse('$baseUrl/notifications'),
        headers: _getHeaders(token: token),
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200 || response.statusCode == 201) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('⚠️ Create notification error: $e');
    }
    return null;
  }

  /// Fetch notification history from backend (GET /api/notifications)
  static Future<List<Map<String, dynamic>>> getNotifications({
    String? recipientUserId,
    String? role,
    String? token,
  }) async {
    try {
      final params = <String, String>{};
      if (recipientUserId != null) params['recipient_user_id'] = recipientUserId;
      if (role != null) params['role'] = role;
      final uri = Uri.parse('$baseUrl/notifications').replace(queryParameters: params.isNotEmpty ? params : null);
      final response = await http.get(
        uri,
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        } else if (data is Map && data['items'] is List) {
          return List<Map<String, dynamic>>.from(data['items']);
        } else if (data is Map && data['jobs'] is List) {
          return List<Map<String, dynamic>>.from(data['jobs']);
        }
      }
    } catch (e) {
      debugPrint('⚠️ Fetch notifications error: $e');
    }
    return [];
  }


  /// Update Responder Real-time / Tactical Coordinates with Live Tracking Orchestration
  static Future<bool> updateResponderLocation({
    required String responderId,
    required double latitude,
    required double longitude,
    double accuracyMeters = 5.0,
    String source = 'GPS',
    bool isEnRoute = false,
    String? token,
  }) async {
    bool expressSuccess = false;
    // 1. Post to live Express notification orchestrator
    try {
      final exprRes = await http.post(
        Uri.parse('$baseUrl/notifications/responders/$responderId/location'),
        headers: _getHeaders(token: token),
        body: jsonEncode({
          'latitude': latitude,
          'longitude': longitude,
          'accuracy': accuracyMeters,
          'isEnRoute': isEnRoute,
        }),
      ).timeout(const Duration(seconds: 8));
      if (exprRes.statusCode == 200 || exprRes.statusCode == 201) {
        expressSuccess = true;
      }
    } catch (e) {
      debugPrint('⚠️ Express live location sync note: $e');
    }

    // 2. Skip separate SIH telemetry when running unified ResQ AI Express backend
    if (sihBaseUrl == baseUrl) {
      return expressSuccess;
    }

    try {
      final locRes = await http.post(
        Uri.parse('$sihBaseUrl/responders/$responderId/location'),
        headers: _getHeaders(token: token),
        body: jsonEncode({
          'latitude': latitude,
          'longitude': longitude,
          'accuracy_meters': accuracyMeters,
          'source': source,
        }),
      ).timeout(const Duration(seconds: 8));

      // 3. Patch primary responder record
      await http.patch(
        Uri.parse('$sihBaseUrl/responders/$responderId'),
        headers: _getHeaders(token: token),
        body: jsonEncode({
          'latitude': latitude,
          'longitude': longitude,
        }),
      ).timeout(const Duration(seconds: 8));

      return expressSuccess || locRes.statusCode == 200 || locRes.statusCode == 201 || locRes.statusCode == 204;
    } catch (e) {
      debugPrint('⚠️ SIH responder location telemetry note: $e');
      return expressSuccess;
    }
  }

  /// Update Responder Availability Status (AVAILABLE, BUSY, OFF_DUTY)
  static Future<bool> updateResponderAvailability({
    required String responderId,
    required String availabilityStatus,
    String? token,
  }) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/responders/$responderId/availability'),
        headers: _getHeaders(token: token),
        body: jsonEncode({
          'availability_status': availabilityStatus,
        }),
      ).timeout(const Duration(seconds: 8));

      return response.statusCode == 200 || response.statusCode == 204;
    } catch (e) {
      debugPrint('⚠️ Update responder availability error: $e');
      return false;
    }
  }

  /// Fetch Open Volunteer Mission Opportunities
  static Future<List<AssignmentModel>> getVolunteerMissions({String? token}) async {
    try {
      final response = await http.get(
        Uri.parse('$sihBaseUrl/assignments?assignment_type=VOLUNTEER'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        final missions = data.map((item) => AssignmentModel.fromMap(item)).toList();

        await LocalStorageService.saveCachedItem('disaster_cache', 'cache_volunteer_missions', data);
        await LocalStorageService.saveCachedItem('disaster_cache', 'cache_ts_volunteer_missions', DateTime.now().toIso8601String());
        return missions;
      }
    } catch (e) {
      debugPrint('⚠️ Fetch volunteer missions network error: $e');
    }

    // Cached fallback
    try {
      final cached = await LocalStorageService.getCachedItem<List<dynamic>>('disaster_cache', 'cache_volunteer_missions');
      if (cached != null) {
        return cached.map((item) => AssignmentModel.fromMap(Map<String, dynamic>.from(item))).toList();
      }
    } catch (cacheErr) {
      debugPrint('⚠️ Error retrieving cached missions: $cacheErr');
    }
    return [];
  }

  /// Record Volunteer Safety Check-in (SAFE, NEED_ASSISTANCE, UNABLE_TO_CHECK_IN)
  static Future<bool> recordSafetyCheckIn({
    required String volunteerId,
    required String safetyStatus,
    String? notes,
    double? latitude,
    double? longitude,
    String? token,
  }) async {
    try {
      // Store in local storage first for resilience
      final checkInData = {
        'volunteer_id': volunteerId,
        'safety_status': safetyStatus,
        'notes': notes,
        'latitude': latitude,
        'longitude': longitude,
        'timestamp': DateTime.now().toIso8601String(),
      };
      await LocalStorageService.saveCachedItem('disaster_cache', 'last_safety_checkin', checkInData);

      // Post audit/status log to backend if reachable
      final response = await http.post(
        Uri.parse('$sihBaseUrl/audit/log'),
        headers: _getHeaders(token: token),
        body: jsonEncode({
          'action': 'VOLUNTEER_SAFETY_CHECKIN',
          'entity_type': 'Volunteer',
          'entity_id': volunteerId,
          'details': 'Volunteer safety check-in: $safetyStatus ${notes != null ? '($notes)' : ''}',
          'meta_data': jsonEncode(checkInData),
        }),
      ).timeout(const Duration(seconds: 6));

      return response.statusCode == 200 || response.statusCode == 201 || response.statusCode == 204;
    } catch (e) {
      debugPrint('⚠️ Record safety check-in backend note: $e');
      // If network fails, local storage save was already successful
      return true;
    }
  }

  // ==================== CITIZEN INCIDENT REPORTING & AI TRIAGE ====================

  /// Submit Citizen Emergency Incident Report (Supports Anonymous and Authenticated Citizens)
  static Future<IncidentReportModel> submitIncidentReport(
    IncidentReportModel report, {
    String? token,
  }) async {
    try {
      final desc = report.description.trim().isNotEmpty
          ? report.description.trim()
          : 'EMERGENCY DISTRESS: Immediate citizen SOS intake.';
      final payload = {
        'title': report.title.trim().isNotEmpty ? report.title.trim() : 'Emergency Incident',
        'incident_type': report.incidentType,
        'description': desc,
        'severity': report.severity,
        'source': report.source,
        'location_name': report.locationName,
        'latitude': report.latitude,
        'longitude': report.longitude,
        'location_accuracy': report.locationAccuracy,
        'location_acquired_at': report.locationAcquiredAt?.toIso8601String(),
        if (report.voiceTranscript != null && report.voiceTranscript!.isNotEmpty)
          'voice_transcript': report.voiceTranscript,
        'client_incident_id': report.clientIncidentId,
        if (report.reportedByUserId != null && report.reportedByUserId!.isNotEmpty)
          'reported_by_user_id': report.reportedByUserId,
        'reporter_name': report.reporterName,
      };

      // 1. Submit to Primary Express ResQ Backend (/api/incidents)
      http.Response? response;
      try {
        response = await http.post(
          Uri.parse('$baseUrl/incidents'),
          headers: _getHeaders(token: token, idempotencyKey: report.clientIncidentId),
          body: jsonEncode(payload),
        ).timeout(const Duration(seconds: 20));
      } catch (expressErr) {
        debugPrint('⚠️ Express /api/incidents submission note: $expressErr');
        // If Express direct failed and sihBaseUrl is distinctly configured, attempt SIH fallback
        if (sihBaseUrl != baseUrl) {
          try {
            response = await http.post(
              Uri.parse('$sihBaseUrl/incidents'),
              headers: _getHeaders(token: token, idempotencyKey: report.clientIncidentId),
              body: jsonEncode(payload),
            ).timeout(const Duration(seconds: 12));
          } catch (sihErr) {
            debugPrint('⚠️ SIH /incidents fallback note: $sihErr');
          }
        }
      }

      if (response != null && (response.statusCode == 200 || response.statusCode == 201)) {
        final data = jsonDecode(response.body);
        if (data is Map) {
          final mapData = Map<String, dynamic>.from(data);
          final serverId = (mapData['id'] ?? mapData['incidentId'] ?? mapData['publicIncidentId'] ?? '').toString().trim();
          if (serverId.isNotEmpty) {
            final serverReport = IncidentReportModel.fromMap(mapData).copyWith(isOfflineQueued: false);
            debugPrint('✅ Online incident confirmed: id=${serverReport.id}, clientIncidentId=${serverReport.clientIncidentId}');
            return serverReport;
          }
        }
        debugPrint('⚠️ Unexpected response payload from /api/incidents (missing server id), preserving locally.');
      } else if (response != null && (response.statusCode == 401 || response.statusCode == 403)) {
        if (token != null && token.isNotEmpty) {
          debugPrint('⚠️ Incident auth failed (HTTP ${response.statusCode}); attempting emergency anonymous fallback');
          try {
            final anonResponse = await http.post(
              Uri.parse('$baseUrl/incidents'),
              headers: _getHeaders(idempotencyKey: report.clientIncidentId),
              body: jsonEncode(payload),
            ).timeout(const Duration(seconds: 8));
            if (anonResponse.statusCode == 200 || anonResponse.statusCode == 201) {
              return IncidentReportModel.fromMap(jsonDecode(anonResponse.body));
            }
          } catch (_) {}
        }
        debugPrint('⚠️ Auth error ${response.statusCode}, preserving incident in offline queue');
      } else if (response != null && response.statusCode >= 400 && response.statusCode < 500) {
        String errMsg = 'Validation failed (${response.statusCode})';
        try {
          final errBody = jsonDecode(response.body);
          if (errBody is Map && (errBody['error'] != null || errBody['detail'] != null)) {
            errMsg = (errBody['error'] ?? errBody['detail']).toString();
          }
        } catch (_) {}
        throw ApiException(
          statusCode: response.statusCode,
          message: errMsg,
          isPermanent: true,
        );
      } else if (response != null) {
        debugPrint('⚠️ Server returned HTTP ${response.statusCode}, falling back to offline queue');
      }
    } on ApiException {
      rethrow;
    } catch (e) {
      debugPrint('⚠️ Submit incident network failed, queueing offline: $e');
    }

    // Persist to offline queue and mark as offline queued with genuinely unique public tracking ID
    await LocalStorageService.enqueueOfflineItem(
      type: 'incident_report',
      id: report.clientIncidentId,
      payload: report.toMap(),
      status: 'PENDING',
    );

    final uniquePublicId = IncidentReportModel.formatOfflinePublicId(report.clientIncidentId);
    debugPrint('📦 Incident queued offline with unique tracking ID: $uniquePublicId (client: ${report.clientIncidentId})');

    return report.copyWith(
      isOfflineQueued: true,
      publicIncidentId: uniquePublicId,
      status: 'AWAITING_SYNC',
      dispatchStatus: 'LOCALLY_QUEUED',
    );
  }

  /// Update existing incident details without creating duplicates (PATCH /api/incidents/:id)
  static Future<IncidentReportModel?> updateIncidentReport(
    String incidentId, {
    String? description,
    String? severity,
    String? status,
    String? token,
  }) async {
    try {
      final payload = <String, dynamic>{};
      if (description != null && description.isNotEmpty) payload['description'] = description;
      if (severity != null && severity.isNotEmpty) payload['severity'] = severity;
      if (status != null && status.isNotEmpty) payload['status'] = status;

      // 1. Submit to Primary Express ResQ Backend (/api/incidents/:id)
      http.Response? response;
      try {
        response = await http.patch(
          Uri.parse('$baseUrl/incidents/$incidentId'),
          headers: _getHeaders(token: token),
          body: jsonEncode(payload),
        ).timeout(const Duration(seconds: 8));
      } catch (expressErr) {
        debugPrint('⚠️ Express /api/incidents/$incidentId update note: $expressErr');
        if (sihBaseUrl != baseUrl) {
          try {
            response = await http.patch(
              Uri.parse('$sihBaseUrl/incidents/$incidentId'),
              headers: _getHeaders(token: token),
              body: jsonEncode(payload),
            ).timeout(const Duration(seconds: 8));
          } catch (sihErr) {
            debugPrint('⚠️ SIH update incident fallback note: $sihErr');
          }
        }
      }

      if (response != null && response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final mapData = data is Map && data['record'] is Map ? Map<String, dynamic>.from(data['record']) : (data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{});
        final updated = IncidentReportModel.fromMap(mapData);
        await LocalStorageService.cacheData('incident_$incidentId', data);
        return updated;
      }
    } catch (e) {
      debugPrint('⚠️ Update incident network failed: $e');
    }
    return null;
  }

  /// Upload photo/video evidence attachment for an incident
  static Future<IncidentMediaItem?> uploadIncidentMedia({
    required String incidentId,
    required String filePath,
    String? token,
  }) async {
    try {
      final uri = Uri.parse('$sihBaseUrl/incidents/$incidentId/media');
      final request = http.MultipartRequest('POST', uri);
      if (token != null) {
        request.headers['Authorization'] = 'Bearer $token';
      }

      final multipartFile = await http.MultipartFile.fromPath(
        'file',
        filePath,
      );
      request.files.add(multipartFile);

      final streamedResponse = await request.send().timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return IncidentMediaItem.fromMap(data);
      }
    } catch (e) {
      debugPrint('⚠️ Media upload network failed, queueing offline: $e');
      // Queue offline media attachment
      await LocalStorageService.enqueueOfflineItem(
        type: 'media_attachment',
        id: '${incidentId}_${DateTime.now().millisecondsSinceEpoch}',
        payload: {
          'incident_id': incidentId,
          'file_path': filePath,
        },
      );
    }
    return null;
  }

  /// Retrieve status and details for an incident report (network with local cache fallback)
  static Future<IncidentReportModel?> getIncidentReport(
    String incidentId, {
    String? token,
  }) async {
    // 1. Try Primary Express ResQ Backend (/api/incidents/:id)
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/incidents/$incidentId'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final model = IncidentReportModel.fromMap(data);
        await LocalStorageService.cacheData('incident_$incidentId', data);
        return model;
      }
    } catch (e) {
      debugPrint('⚠️ Get Express incident report note: $e');
    }

    // 2. Fallback to SIH if distinctly configured
    if (sihBaseUrl != baseUrl) {
      try {
        final response = await http.get(
          Uri.parse('$sihBaseUrl/incidents/$incidentId'),
          headers: _getHeaders(token: token),
        ).timeout(const Duration(seconds: 6));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          final model = IncidentReportModel.fromMap(data);
          await LocalStorageService.cacheData('incident_$incidentId', data);
          return model;
        }
      } catch (e) {
        debugPrint('⚠️ Get SIH incident report error: $e');
      }
    }

    // Offline cache fallback
    try {
      final cached = await LocalStorageService.getCachedData('incident_$incidentId');
      if (cached is Map<String, dynamic>) {
        return IncidentReportModel.fromMap(cached);
      }
    } catch (_) {}

    return null;
  }

  /// Retrieve list of incident reports from both Express Backend and SIH Engine
  static Future<List<IncidentReportModel>> getIncidentReports({
    String? token,
    String? status,
  }) async {
    // Express is the authoritative incident source. Do not serve stale cache or a
    // separate SIH incident set as if it were a live operational incident record.
    final response = await http.get(
      Uri.parse('$baseUrl/incidents'),
      headers: _getHeaders(token: token),
    ).timeout(const Duration(seconds: 12));

    if (response.statusCode != 200) {
      throw ApiException(
        statusCode: response.statusCode,
        message: 'Backend incident service returned HTTP ${response.statusCode}',
        isPermanent: false,
      );
    }

    final data = jsonDecode(response.body);
    final Map<String, IncidentReportModel> combinedMap = {};
    List rawList = [];
    if (data is Map && data['items'] is List) {
      rawList = data['items'] as List;
    } else if (data is Map && data['incidents'] is List) {
      rawList = data['incidents'] as List;
    } else if (data is List) {
      rawList = data;
    }

    for (final item in rawList) {
      if (item is Map) {
        final model = IncidentReportModel.fromMap(Map<String, dynamic>.from(item));
        final key = model.clientIncidentId.isNotEmpty ? model.clientIncidentId : model.id;
        if (key.isNotEmpty) combinedMap[key] = model;
      }
    }

    // Notification ledger enrichment is optional and must never be treated as a
    // second incident source.
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/notifications/incidents'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map && data['incidents'] is List) {
          final List rawList = data['incidents'] as List;
          for (final item in rawList) {
            if (item is Map) {
              final model = IncidentReportModel.fromMap(Map<String, dynamic>.from(item));
              final key = model.clientIncidentId.isNotEmpty ? model.clientIncidentId : model.id;
              if (key.isNotEmpty) {
                if (combinedMap.containsKey(key)) {
                  final existing = combinedMap[key]!;
                  combinedMap[key] = existing.copyWith(
                    aiAnalysis: model.aiAnalysis ?? existing.aiAnalysis,
                    aiAnalysisStatus: model.aiAnalysisStatus != 'PENDING' ? model.aiAnalysisStatus : existing.aiAnalysisStatus,
                    dispatchStatus: model.dispatchStatus,
                    status: model.status,
                    notificationDeliveryStatus: model.notificationDeliveryStatus,
                  );
                } else {
                  combinedMap[key] = model;
                }
              }
            }
          }
        }
      }
    } catch (e) {
      debugPrint('⚠️ Get Express orchestrator incidents note: $e');
    }

    return combinedMap.values.toList();
  }

  /// Perform AI text situational triage (with fallback to Express Gemini service)
  static Future<IncidentAiAnalysisData?> analyzeIncidentText(
    String text, {
    String? token,
  }) async {
    // 1. Try unified ResQ AI Express AI analyzer
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/ai/analyze/text'),
        headers: _getHeaders(token: token),
        body: jsonEncode({'text': text}),
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return IncidentAiAnalysisData.fromMap(data);
      }
    } catch (e) {
      debugPrint('⚠️ Express AI /ai/analyze/text unavailable, trying /alerts/analyze fallback: $e');
    }

    // 2. Resilient fallback to Express Gemini service
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/alerts/analyze'),
        headers: _getHeaders(token: token),
        body: jsonEncode({'message': text}),
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final sevNum = data['severity'] ?? 3;
        final sevStr = sevNum >= 5 ? 'P1_CRITICAL' : sevNum >= 4 ? 'P2_HIGH' : sevNum >= 3 ? 'P3_MODERATE' : 'P4_LOW';
        return IncidentAiAnalysisData(
          summary: data['analysis'] ?? 'Emergency situation analyzed.',
          severity: sevStr,
          confidence: data['isGenuine'] == true ? 0.90 : 0.40,
          assessmentReason: 'Derived from AI crisis analysis triage.',
          recommendedActions: ['Notify nearest emergency responders', 'Verify caller safety status'],
        );
      }
    } catch (e) {
      debugPrint('⚠️ Express AI fallback error: $e');
    }

    return null;
  }

  /// Fetch registered and verified emergency agencies (GET /api/agencies)
  static Future<List<Map<String, dynamic>>> getAgencies({String? token}) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/agencies'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
    } catch (e) {
      debugPrint('⚠️ Fetch agencies error: $e');
    }
    return [];
  }

  /// Fetch authorized responder live operational registry (GET /api/responders)
  static Future<List<Map<String, dynamic>>> getResponders({String? token}) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/responders'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
      }
    } catch (e) {
      debugPrint('⚠️ Fetch responders error: $e');
    }
    return [];
  }

  // ==================== OPERATIONAL GIS & GOOGLE ROUTES API ====================

  /// Fetch authoritative backend GIS overview
  static Future<GisOverviewModel> getGisOverview({String? token}) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/gis/overview'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        final model = GisOverviewModel.fromMap(data);
        await LocalStorageService.cacheData('gis_overview', data);
        await LocalStorageService.cacheData('gis_overview_last_updated', DateTime.now().toIso8601String());
        return model;
      }
    } catch (e) {
      debugPrint('⚠️ Fetch GIS overview error, falling back to cache/seed defaults: $e');
    }

    // Attempt cache read
    final cached = await LocalStorageService.getCachedData('gis_overview');
    if (cached is Map<String, dynamic>) {
      return GisOverviewModel.fromMap(cached);
    }

    // Return authoritative demonstration defaults
    return GisOverviewModel(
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
  }

  /// Fetch dynamic geographic relationship for an active incident
  static Future<Map<String, dynamic>?> getGisRelationship({
    String? incidentId,
    double? lat,
    double? lng,
    String? token,
  }) async {
    try {
      final queryParams = <String>[];
      if (incidentId != null && incidentId.isNotEmpty) {
        queryParams.add('incident_id=$incidentId');
      }
      if (lat != null) queryParams.add('lat=$lat');
      if (lng != null) queryParams.add('lng=$lng');

      final queryStr = queryParams.isNotEmpty ? '?${queryParams.join('&')}' : '';
      final response = await http.get(
        Uri.parse('$baseUrl/gis/relationship$queryStr'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('⚠️ Fetch GIS relationship error: $e');
    }
    return null;
  }

  // ==================== AUTHORITATIVE PUSH & SMS DELIVERY ====================

  /// Register mobile device FCM token with Express backend (POST /api/notifications/register-device)
  static Future<bool> registerDeviceToken({
    required String token,
    required String role,
    String? userId,
    String? agencyId,
    double? latitude,
    double? longitude,
    List<String>? capabilities,
    String? availability,
    String? phone,
    String? authToken,
  }) async {
    try {
      final payload = <String, dynamic>{
        'token': token,
        'role': role.toUpperCase(),
        'userId': userId ?? 'anonymous',
        'agencyId': agencyId,
      };
      if (latitude != null) payload['latitude'] = latitude;
      if (longitude != null) payload['longitude'] = longitude;
      if (capabilities != null) payload['capabilities'] = capabilities;
      if (availability != null) payload['availability'] = availability;
      if (phone != null) payload['phone'] = phone;

      final response = await http.post(
        Uri.parse('$baseUrl/notifications/register-device'),
        headers: _getHeaders(token: authToken),
        body: jsonEncode(payload),
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200 || response.statusCode == 201) {
        debugPrint('✅ FCM device token registered with backend for role: $role');
        return true;
      }
    } catch (e) {
      debugPrint('⚠️ Register device token error: $e');
    }
    return false;
  }

  /// Automatic report distribution via Express backend (POST /api/notifications/distribute)
  /// Notifies Admins, identifies eligible nearby responders (unassigned), notifies responders & agencies, dispatches SMS
  static Future<Map<String, dynamic>?> distributeIncidentReport({
    required IncidentReportModel incident,
    String? contactPhone,
    Map<String, dynamic>? dispatchPolicy,
    String? token,
  }) async {
    try {
      final incMap = incident.toMap();
      if ((incMap['id'] == null || incMap['id'].toString().isEmpty) && incident.clientIncidentId.isNotEmpty) {
        incMap['id'] = incident.clientIncidentId;
      }
      final payload = <String, dynamic>{
        'incident': incMap,
      };
      if (contactPhone != null && contactPhone.isNotEmpty) {
        payload['contactPhone'] = contactPhone;
      }
      if (dispatchPolicy != null) {
        payload['dispatchPolicy'] = dispatchPolicy;
      }

      final response = await http.post(
        Uri.parse('$baseUrl/notifications/distribute'),
        headers: _getHeaders(
          token: token,
          idempotencyKey: incident.clientIncidentId.isNotEmpty ? incident.clientIncidentId : incident.id,
        ),
        body: jsonEncode(payload),
      ).timeout(const Duration(seconds: 12));

      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
      }
    } catch (e) {
      debugPrint('⚠️ Distribute incident report network error: $e');
    }
    return null;
  }

  /// Query live multi-channel orchestrator status for an incident (GET /api/notifications/orchestrator-status/:incidentId)
  static Future<Map<String, dynamic>?> getIncidentOrchestratorStatus(String incidentId, {String? token}) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/notifications/orchestrator-status/$incidentId'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
      }
    } catch (e) {
      debugPrint('⚠️ Fetch orchestrator status error: $e');
    }
    return null;
  }

  /// Responder Acknowledges Incident Notification (POST /api/notifications/acknowledge)
  static Future<bool> acknowledgeIncidentNotification({
    required String incidentId,
    required String responderId,
    String? token,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/notifications/acknowledge'),
        headers: _getHeaders(token: token),
        body: jsonEncode({
          'incidentId': incidentId,
          'responderId': responderId,
        }),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        return decoded['success'] == true;
      }
    } catch (e) {
      debugPrint('⚠️ Acknowledge incident notification error: $e');
    }
    return false;
  }

  /// Escalate unacknowledged or delayed incident (POST /api/notifications/escalate)
  static Future<bool> escalateIncidentNotification({
    required String incidentId,
    String? reason,
    String? token,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/notifications/escalate'),
        headers: _getHeaders(token: token),
        body: jsonEncode({
          'incidentId': incidentId,
          'reason': reason ?? 'No responder acknowledgment within threshold',
        }),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        return decoded['success'] == true;
      }
    } catch (e) {
      debugPrint('⚠️ Escalate incident notification error: $e');
    }
    return false;
  }

  /// Dispatch authoritative SMS alert via Express Fast2SMS gateway (POST /api/alerts/dispatch-sms)
  static Future<Map<String, dynamic>?> dispatchSmsAlert({
    required String phone,
    required String message,
    String? incidentId,
    String? idempotencyKey,
    String? token,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/alerts/dispatch-sms'),
        headers: _getHeaders(token: token),
        body: jsonEncode({
          'phone': phone,
          'message': message,
          'incidentId': incidentId,
          'idempotencyKey': idempotencyKey,
        }),
      ).timeout(const Duration(seconds: 12));

      if (response.statusCode == 200 || response.statusCode == 400) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('⚠️ Dispatch SMS error: $e');
    }
    return null;
  }

  /// Dispatch authoritative push notification via Express FCM service (POST /api/notifications/dispatch-push)
  static Future<Map<String, dynamic>?> dispatchPushNotification({
    required Map<String, dynamic> incidentData,
    required String targetRole,
    String? agencyType,
    bool force = false,
    String? token,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/notifications/dispatch-push'),
        headers: _getHeaders(token: token),
        body: jsonEncode({
          'incident': incidentData,
          'targetRole': targetRole,
          'agencyType': agencyType,
          'force': force,
        }),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('⚠️ Dispatch push error: $e');
    }
    return null;
  }

  // ==================== PREDICTIVE INTELLIGENCE & TRACKING API ====================

  /// Fetch environmental telemetry & predictive spatial risk overview (GET /api/notifications/predictive/risk-overview)
  static Future<Map<String, dynamic>?> getPredictiveRiskOverview({
    double? latitude,
    double? longitude,
    String? token,
  }) async {
    try {
      final queryParams = <String, String>{};
      if (latitude != null) queryParams['lat'] = latitude.toString();
      if (longitude != null) queryParams['lng'] = longitude.toString();
      final uri = Uri.parse('$baseUrl/notifications/predictive/risk-overview')
          .replace(queryParameters: queryParams.isNotEmpty ? queryParams : null);

      final response = await http.get(
        uri,
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
      }
    } catch (e) {
      debugPrint('⚠️ Fetch predictive risk overview error: $e');
    }
    return null;
  }

  /// Fetch defined spatial risk zones (GET /api/notifications/predictive/risk-zones)
  static Future<List<Map<String, dynamic>>?> getPredictiveRiskZones({String? token}) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/notifications/predictive/risk-zones'),
        headers: _getHeaders(token: token),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic> && decoded['zones'] is List) {
          return List<Map<String, dynamic>>.from(decoded['zones']);
        }
      }
    } catch (e) {
      debugPrint('⚠️ Fetch predictive risk zones error: $e');
    }
    return null;
  }

  /// Community responder acknowledges assigned safe peripheral task (POST /api/notifications/community-responders/acknowledge)
  static Future<bool> acknowledgeCommunityTask({
    required String incidentId,
    required String communityResponderId,
    String taskType = 'PERIMETER_WARNING',
    String? notes,
    String? token,
  }) async {
    try {
      final payload = <String, dynamic>{
        'incidentId': incidentId,
        'communityResponderId': communityResponderId,
        'taskType': taskType,
      };
      if (notes != null && notes.isNotEmpty) payload['notes'] = notes;

      final response = await http.post(
        Uri.parse('$baseUrl/notifications/community-responders/acknowledge'),
        headers: _getHeaders(token: token),
        body: jsonEncode(payload),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        return decoded['success'] == true;
      }
    } catch (e) {
      debugPrint('⚠️ Acknowledge community task error: $e');
    }
    return false;
  }

  /// Official Emergency Service Acknowledges incident dispatch (POST /api/notifications/agencies/acknowledge)
  static Future<bool> acknowledgeOfficialService({
    required String incidentId,
    required String agencyId,
    String? eta,
    String? notes,
    String? token,
  }) async {
    try {
      final payload = <String, dynamic>{
        'incidentId': incidentId,
        'agencyId': agencyId,
      };
      if (eta != null && eta.isNotEmpty) payload['eta'] = eta;
      if (notes != null && notes.isNotEmpty) payload['notes'] = notes;

      final response = await http.post(
        Uri.parse('$baseUrl/notifications/agencies/acknowledge'),
        headers: _getHeaders(token: token),
        body: jsonEncode(payload),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        return decoded['success'] == true;
      }
    } catch (e) {
      debugPrint('⚠️ Acknowledge official service error: $e');
    }
    return false;
  }
}

class TimeoutException implements Exception {
  final String message;
  TimeoutException(this.message);
  
  @override
  String toString() => message;
}

class ApiException implements Exception {
  final int statusCode;
  final String message;
  final dynamic details;
  final bool isPermanent;

  const ApiException({
    required this.statusCode,
    required this.message,
    this.details,
    this.isPermanent = false,
  });

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class BackendConfigurationException implements Exception {
  final String serviceName;
  final String message;

  const BackendConfigurationException(this.serviceName, this.message);

  @override
  String toString() => 'BackendConfigurationException($serviceName): $message';
}

/// Categorized network & backend connectivity status for high-fidelity diagnostics
enum ConnectivityDiagnosticResult {
  allHealthy,
  deviceOffline,
  internetUnavailable,
  expressUnreachable,
  fastApiUnreachable,
  bothBackendsUnreachable,
  cleartextPolicyBlocked,
  timeout,
  authFailed,
  backendError,
}

/// Comprehensive diagnostic audit of device network & backend reachability
class BackendDiagnosticReport {
  final ConnectivityDiagnosticResult overallStatus;
  final bool deviceNetworkAvailable;
  final bool internetReachable;
  final bool expressHealthy;
  final int? expressStatusCode;
  final String? expressError;
  final bool fastApiHealthy;
  final int? fastApiStatusCode;
  final String? fastApiError;
  final String activeExpressUrl;
  final String activeSihUrl;
  final String diagnosticMessage;
  final String recommendedAction;
  final DateTime timestamp;

  const BackendDiagnosticReport({
    required this.overallStatus,
    required this.deviceNetworkAvailable,
    required this.internetReachable,
    required this.expressHealthy,
    this.expressStatusCode,
    this.expressError,
    required this.fastApiHealthy,
    this.fastApiStatusCode,
    this.fastApiError,
    required this.activeExpressUrl,
    required this.activeSihUrl,
    required this.diagnosticMessage,
    required this.recommendedAction,
    required this.timestamp,
  });

  Map<String, dynamic> toMap() => {
    'overallStatus': overallStatus.name,
    'deviceNetworkAvailable': deviceNetworkAvailable,
    'internetReachable': internetReachable,
    'expressHealthy': expressHealthy,
    'expressStatusCode': expressStatusCode,
    'expressError': expressError,
    'fastApiHealthy': fastApiHealthy,
    'fastApiStatusCode': fastApiStatusCode,
    'fastApiError': fastApiError,
    'activeExpressUrl': activeExpressUrl,
    'activeSihUrl': activeSihUrl,
    'diagnosticMessage': diagnosticMessage,
    'recommendedAction': recommendedAction,
    'timestamp': timestamp.toIso8601String(),
  };

  @override
  String toString() => 'BackendDiagnosticReport(status: ${overallStatus.name}, express: $expressHealthy, fastApi: $fastApiHealthy)';
}

