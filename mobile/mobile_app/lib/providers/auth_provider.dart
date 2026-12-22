import 'package:flutter/material.dart';
import '../models/user_model.dart';
import '../services/api_service.dart';
import '../services/local_storage_service.dart';

class AuthProvider extends ChangeNotifier {
  UserModel? _currentUser;
  bool _isLoading = false;
  String? _error;
  bool _isAuthenticated = false;
  String? _authToken;

  UserModel? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isAuthenticated => _isAuthenticated;
  String? get authToken => _authToken;

  /// Initialize auth state from local storage
  Future<void> initializeAuth() async {
    _isLoading = true;
    notifyListeners();

    try {
      final userData = await LocalStorageService.getUser('current_user');
      if (userData != null) {
        _currentUser = UserModel(
          id: userData['id'] ?? '',
          name: userData['name'] ?? '',
          email: userData['email'] ?? '',
          phoneNumber: userData['phoneNumber'] ?? userData['phone'],
          role: userData['role'] ?? 'user',
          agencyId: userData['agencyId'] ?? userData['agency_id'],
          responderId: userData['responderId'] ?? userData['responder_id'],
          createdAt: DateTime.parse(userData['createdAt'] ?? DateTime.now().toIso8601String()),
        );
        _authToken = userData['authToken']?.toString();
        _isAuthenticated = true;
        _error = null;
      } else {
        // Prototype Default: Open application immediately as Citizen (Public User)
        _currentUser = UserModel(
          id: 'citizen_public',
          name: 'Citizen (Public)',
          email: 'citizen@resq.ai',
          role: 'user',
          createdAt: DateTime.now(),
        );
        _isAuthenticated = true;
        _error = null;
      }
    } catch (e) {
      debugPrint('❌ Auth init error: $e');
      _error = 'Failed to initialize auth';
    }

    _isLoading = false;
    notifyListeners();
  }

  /// Generic Authentication (mock implementation for MVP)
  Future<bool> authenticateUser(String name, String email, String password) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      // Mock authentication logic - replace with actual Firebase email/pass later
      await Future.delayed(const Duration(seconds: 2));

      if (email.isEmpty || password.isEmpty) {
        throw Exception('Email and Password cannot be empty.');
      }

      final user = UserModel(
        id: 'user_${DateTime.now().millisecondsSinceEpoch}',
        name: name.isEmpty ? 'Anonymous User' : name,
        email: email,
        role: 'user', // Defaults to user until onboarding updates it
        createdAt: DateTime.now(),
      );

      _currentUser = user;
      _isAuthenticated = true;
      _authToken = 'mock_auth_token_${DateTime.now().millisecondsSinceEpoch}';

      await LocalStorageService.saveUser('current_user', {
        'id': user.id,
        'name': user.name,
        'email': user.email,
        'role': user.role,
        'createdAt': user.createdAt.toUtc().toIso8601String(),
      });

      debugPrint('✅ Login successful: ${user.email}');
      return true;
    } catch (e) {
      _error = 'Login failed: $e';
      debugPrint('❌ Login error: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Login with Google (mock implementation)
  Future<bool> loginWithGoogle() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await Future.delayed(const Duration(seconds: 1));

      final user = UserModel(
        id: 'google_${DateTime.now().millisecondsSinceEpoch}',
        name: 'Google User',
        email: 'user@gmail.com',
        role: 'user',
        createdAt: DateTime.now(),
      );

      _currentUser = user;
      _isAuthenticated = true;
      _authToken = 'mock_google_token_${DateTime.now().millisecondsSinceEpoch}';

      await LocalStorageService.saveUser('current_user', {
        'id': user.id,
        'name': user.name,
        'email': user.email,
        'role': user.role,
        'createdAt': user.createdAt.toUtc().toIso8601String(),
      });

      debugPrint('✅ Google login successful: ${user.email}');
      return true;
    } catch (e) {
      _error = 'Google login failed: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Login with Phone OTP (mock implementation)
  Future<bool> loginWithPhoneOTP(String phoneNumber, String otp) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await Future.delayed(const Duration(seconds: 2));

      // Mock verification
      if (otp == '000000') {
        final user = UserModel(
          id: 'phone_${phoneNumber.hashCode}',
          name: phoneNumber,
          phoneNumber: phoneNumber,
          email: '$phoneNumber@emergency.app',
          role: 'user',
          createdAt: DateTime.now(),
        );

        _currentUser = user;
        _isAuthenticated = true;
        _authToken = 'mock_phone_token_${DateTime.now().millisecondsSinceEpoch}';

        await LocalStorageService.saveUser('current_user', {
          'id': user.id,
          'name': user.name,
          'phoneNumber': phoneNumber,
          'role': user.role,
          'createdAt': user.createdAt.toUtc().toIso8601String(),
        });

        debugPrint('✅ Phone OTP login successful: $phoneNumber');
        return true;
      } else {
        throw Exception('Invalid OTP');
      }
    } catch (e) {
      _error = 'Phone OTP login failed: $e';
      debugPrint('❌ Phone OTP login error: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Anonymous login
  Future<bool> loginAnonymously() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final user = UserModel(
        id: 'anonymous_${DateTime.now().millisecondsSinceEpoch}',
        name: 'Anonymous User',
        email: 'anonymous@emergency.app',
        role: 'user',
        createdAt: DateTime.now(),
      );

      _currentUser = user;
      _isAuthenticated = true;
      _authToken = 'mock_anonymous_token_${DateTime.now().millisecondsSinceEpoch}';

      await LocalStorageService.saveUser('current_user', {
        'id': user.id,
        'name': user.name,
        'email': user.email,
        'role': user.role,
        'createdAt': user.createdAt.toUtc().toIso8601String(),
      });

      debugPrint('✅ Anonymous login successful');
      return true;
    } catch (e) {
      _error = 'Anonymous login failed: $e';
      debugPrint('❌ Anonymous login error: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Supported operational roles: Exactly TWO official emergency services and ONE general responder role
  static const Map<String, Map<String, String>> predefinedRoles = {
    'fire_rescue': {
      'key': 'fire_rescue',
      'title': 'Fire & Rescue (Official)',
      'subtitle': 'Tiptur Fire & Rescue Command (+91 9019075061)',
      'email': 'service.fire@resq.ai',
      'password': 'Service@123',
      'role': 'emergency_service',
      'agencyId': 'AGY-FIRE-TIPTUR',
      'phone': '+919019075061',
      'serviceType': 'FIRE_RESCUE',
      'description': 'Official Fire & Rescue Command: Structural fire suppression, extraction, hazmat containment.',
    },
    'medical': {
      'key': 'medical',
      'title': 'Medical Emergency Service (Official)',
      'subtitle': 'Tiptur District Hospital EMS (+91 7975419194)',
      'email': 'service.ems@resq.ai',
      'password': 'Service@123',
      'role': 'emergency_service',
      'agencyId': 'AGY-EMS-TIPTUR',
      'phone': '+917975419194',
      'serviceType': 'MEDICAL',
      'description': 'Official Medical Emergency Service: Triage, paramedic dispatch, trauma care, ambulance routing.',
    },
    'responder': {
      'key': 'responder',
      'title': 'Citizen Responder (Community)',
      'subtitle': 'Ordinary nearby person providing voluntary safe assistance (+91 7760589665)',
      'email': 'responder1a.fire@resq.ai',
      'password': 'Responder@123',
      'role': 'responder',
      'phone': '+917760589665',
      'responderId': '96239d80-0c6a-4644-be4e-fcd384be0138',
      'description': 'Ordinary nearby citizen providing voluntary assistance. Kept strictly separate from official emergency services.',
    },
    'admin': {
      'key': 'admin',
      'title': 'System Administrator',
      'subtitle': 'Command dashboard, all incidents, resource allocation & GIS map',
      'email': 'admin@resq.ai',
      'password': 'Admin@ResQ2026',
      'role': 'admin',
      'description': 'Admin access: Command center, incident oversight, resource matching.',
    },
    'citizen': {
      'key': 'citizen',
      'title': 'Citizen (Public)',
      'subtitle': 'One-tap SOS, incident reporting, active tracking & public intelligence',
      'email': 'citizen@resq.ai',
      'role': 'user',
      'description': 'Public access: One-tap SOS, incident reports, live warnings & shelter locator.',
    },
  };

  /// Role convenience queries
  bool get isAdmin => _currentUser?.role.toLowerCase() == 'admin';
  bool get isEmergencyService => _currentUser?.role.toLowerCase() == 'emergency_service' || _currentUser?.role.toLowerCase() == 'agency' || _currentUser?.role.toLowerCase() == 'fire_rescue' || _currentUser?.role.toLowerCase() == 'medical';
  bool get isResponder => _currentUser?.role.toLowerCase() == 'responder';
  bool get isCitizen => !isAdmin && !isEmergencyService && !isResponder;

  /// Static route resolution for any role string (Requirement Priority 2)
  static String homeRouteForRole(String? role) {
    final r = role?.toLowerCase() ?? 'user';
    switch (r) {
      case 'admin':
        return '/admin';
      case 'emergency_service':
      case 'emergency_services':
      case 'agency':
      case 'agency_admin':
      case 'fire_rescue':
      case 'medical':
        return '/emergency-services';
      case 'responder':
      case 'volunteer':
        return '/responder-operations';
      case 'user':
      case 'citizen':
      default:
        return '/home';
    }
  }

  /// Returns the authoritative home route for the active operational role
  String get homeRouteForCurrentRole => homeRouteForRole(_currentUser?.role);

  /// Switch active operational role without forcing an unnecessary login screen
  Future<bool> switchRole(String roleKey) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final config = predefinedRoles[roleKey] ??
          (roleKey == 'emergency_service' ? predefinedRoles['agency'] : null) ??
          predefinedRoles['citizen']!;
      final targetRole = config['role'] ?? 'user';
      final email = config['email'] ?? 'citizen@resq.ai';
      final password = config['password'];

      if (_isTestingOverride) {
        _currentUser = UserModel(
          id: 'test_${roleKey}_123',
          name: config['title']!,
          email: email,
          role: targetRole,
          agencyId: config['agencyId'],
          responderId: config['responderId'],
          createdAt: DateTime.now(),
        );
        _authToken = 'test_token_$roleKey';
      } else if (password != null && password.isNotEmpty) {
        // Authenticate against real FastAPI backend to obtain genuine JWT token
        final authResult = await ApiService.login(email: email, password: password);
        if (authResult != null && authResult['access_token'] != null) {
          _authToken = authResult['access_token']?.toString();
          final userData = authResult['user'] as Map<String, dynamic>? ?? {};

          _currentUser = UserModel(
            id: userData['id']?.toString() ?? 'usr_${DateTime.now().millisecondsSinceEpoch}',
            name: userData['name']?.toString() ?? config['title']!,
            email: userData['email']?.toString() ?? email,
            phoneNumber: userData['phone']?.toString(),
            role: targetRole,
            agencyId: userData['agency_id']?.toString() ?? config['agencyId'],
            responderId: userData['responder_id']?.toString() ?? config['responderId'],
            createdAt: DateTime.now(),
          );
        } else {
          // If backend offline or unreachable, set role locally with simulation note
          debugPrint('⚠️ Backend login unreachable for $email, setting role locally');
          _currentUser = UserModel(
            id: config['responderId'] ?? config['agencyId'] ?? 'demo_${roleKey}_${DateTime.now().millisecondsSinceEpoch}',
            name: config['title']!,
            email: email,
            phoneNumber: config['phone'],
            role: targetRole,
            agencyId: config['agencyId'],
            responderId: config['responderId'],
            createdAt: DateTime.now(),
          );
          _authToken = null;
        }
      } else {
        // Public Citizen or Volunteer role (no password required)
        _currentUser = UserModel(
          id: 'user_${roleKey}_${DateTime.now().millisecondsSinceEpoch}',
          name: config['title']!,
          email: email,
          role: targetRole,
          agencyId: config['agencyId'],
          responderId: config['responderId'],
          createdAt: DateTime.now(),
        );
        _authToken = null;
      }

      _isAuthenticated = true;

      if (!_isTestingOverride) {
        // Persist in local storage
        await LocalStorageService.saveUser('current_user', {
          'id': _currentUser!.id,
          'name': _currentUser!.name,
          'email': _currentUser!.email,
          'phoneNumber': _currentUser!.phoneNumber,
          'role': _currentUser!.role,
          'agencyId': _currentUser!.agencyId,
          'responderId': _currentUser!.responderId,
          'authToken': _authToken,
          'createdAt': _currentUser!.createdAt.toUtc().toIso8601String(),
        });
      }

      debugPrint('✅ Switched active operational role to: ${_currentUser!.role} (${_currentUser!.name})');
      return true;
    } catch (e) {
      _error = 'Failed to switch role: $e';
      debugPrint('❌ Switch role error: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  bool _isTestingOverride = false;

  /// Enable test mode to bypass network auth in switchRole
  @visibleForTesting
  void setTestingMode(bool isTesting) {
    _isTestingOverride = isTesting;
  }

  /// Helper for unit/widget testing without network I/O
  @visibleForTesting
  void setRoleForTesting(String roleKey) {
    final config = predefinedRoles[roleKey] ??
        (roleKey == 'emergency_service' ? predefinedRoles['agency'] : null) ??
        predefinedRoles['citizen']!;
    _currentUser = UserModel(
      id: 'test_${roleKey}_123',
      name: config['title']!,
      email: config['email'] ?? 'test@resq.ai',
      role: config['role'] ?? 'user',
      createdAt: DateTime.now(),
    );
    _isAuthenticated = true;
    _authToken = 'test_token_$roleKey';
    _isLoading = false;
    _error = null;
    notifyListeners();
  }

  /// Update user role
  Future<void> updateUserRole(String role) async {
    if (_currentUser == null) return;

    try {
      _currentUser = _currentUser!.copyWith(role: role);
      await LocalStorageService.saveUser('current_user', {
        'id': _currentUser!.id,
        'name': _currentUser!.name,
        'email': _currentUser!.email,
        'role': _currentUser!.role,
        'createdAt': _currentUser!.createdAt.toUtc().toIso8601String(),
      });

      // Also sync to backend if token available
      if (_authToken != null) {
        await ApiService.upsertUser(
          userId: _currentUser!.id,
          userData: {'role': role},
          token: _authToken,
        );
      }

      notifyListeners();
      debugPrint('✅ User role updated: $role');
    } catch (e) {
      debugPrint('❌ Update role error: $e');
    }
  }

  /// Logout
  Future<void> logout() async {
    try {
      _currentUser = null;
      _isAuthenticated = false;
      _authToken = null;
      _error = null;

      await LocalStorageService.clearAll();
      notifyListeners();
      debugPrint('✅ Logout successful');
    } catch (e) {
      debugPrint('❌ Logout error: $e');
    }
  }

  /// Clear error
  void clearError() {
    _error = null;
    notifyListeners();
  }
}
