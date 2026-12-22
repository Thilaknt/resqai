import 'dart:convert';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:flutter/material.dart';
import '../models/alert_model.dart';

class LocalStorageService {
  static final LocalStorageService _instance = LocalStorageService._internal();

  factory LocalStorageService() {
    return _instance;
  }

  LocalStorageService._internal();

  static const String alertBoxName = 'alerts';
  static const String userBoxName = 'user';
  static const String settingsBoxName = 'settings';
  static const String offlineQueueBoxName = 'offline_queue';
  static const String cacheBoxName = 'disaster_cache';
  static const String incidentStoreBoxName = 'incident_store';

  /// Initialize Hive and open all required boxes
  static Future<void> initialize() async {
    try {
      final allOpen = Hive.isBoxOpen(alertBoxName) &&
          Hive.isBoxOpen(userBoxName) &&
          Hive.isBoxOpen(settingsBoxName) &&
          Hive.isBoxOpen(offlineQueueBoxName) &&
          Hive.isBoxOpen(cacheBoxName) &&
          Hive.isBoxOpen(incidentStoreBoxName);

      if (allOpen) {
        debugPrint('ℹ️ Local storage already fully initialized.');
        return;
      }

      try {
        await Hive.initFlutter();
      } catch (_) {
        // May already be initialized in test environment or primary isolate
      }
      
      // Open core and offline boxes idempotently
      if (!Hive.isBoxOpen(alertBoxName)) await Hive.openBox<String>(alertBoxName);
      if (!Hive.isBoxOpen(userBoxName)) await Hive.openBox<String>(userBoxName);
      if (!Hive.isBoxOpen(settingsBoxName)) await Hive.openBox<String>(settingsBoxName);
      if (!Hive.isBoxOpen(offlineQueueBoxName)) await Hive.openBox<String>(offlineQueueBoxName);
      if (!Hive.isBoxOpen(cacheBoxName)) await Hive.openBox<String>(cacheBoxName);
      if (!Hive.isBoxOpen(incidentStoreBoxName)) await Hive.openBox<String>(incidentStoreBoxName);
      
      debugPrint('✅ Local storage initialized with offline queue & cache');
    } catch (e) {
      debugPrint('❌ Local storage init error: $e');
    }
  }

  // ==================== EXISTING EMERGENCY SOS ALERTS ====================

  /// Save an emergency alert locally
  static Future<void> saveAlert(AlertModel alert) async {
    try {
      final box = Hive.box<String>(alertBoxName);
      final alertJson = {
        'id': alert.id,
        'userId': alert.userId,
        'triggerType': alert.triggerType,
        'message': alert.message,
        'latitude': alert.latitude,
        'longitude': alert.longitude,
        'status': alert.status,
        'createdAt': alert.createdAt.toUtc().toIso8601String(),
        'severity': alert.severity,
        'synced': alert.synced,
      };
      
      await box.put(alert.id, jsonEncode(alertJson));
      debugPrint('💾 Alert saved locally: ${alert.id}');
    } catch (e) {
      debugPrint('❌ Save alert error: $e');
    }
  }

  /// Get all unsynced alerts
  static Future<List<AlertModel>> getUnsyncedAlerts() async {
    try {
      final box = Hive.box<String>(alertBoxName);
      final alerts = <AlertModel>[];
      
      for (var value in box.values) {
        try {
          final alertMap = _decodeJsonMap(value);
          if (alertMap != null && alertMap['synced'] != true) {
            alerts.add(AlertModel(
              id: alertMap['id']?.toString() ?? '',
              userId: alertMap['userId']?.toString() ?? '',
              triggerType: alertMap['triggerType']?.toString() ?? 'button',
              message: alertMap['message']?.toString() ?? '',
              latitude: (alertMap['latitude'] as num?)?.toDouble() ?? 0.0,
              longitude: (alertMap['longitude'] as num?)?.toDouble() ?? 0.0,
              status: alertMap['status']?.toString() ?? 'pending',
              createdAt: DateTime.tryParse(alertMap['createdAt']?.toString() ?? '') ?? DateTime.now(),
              severity: (alertMap['severity'] as num?)?.toInt() ?? 5,
              synced: false,
            ));
          }
        } catch (e) {
          debugPrint('⚠️ Error parsing alert: $e');
        }
      }
      
      return alerts;
    } catch (e) {
      debugPrint('❌ Get unsynced alerts error: $e');
      return [];
    }
  }

  /// Mark alert as synced
  static Future<void> markAlertSynced(String alertId) async {
    try {
      final box = Hive.box<String>(alertBoxName);
      final value = box.get(alertId);
      
      if (value != null) {
        final alertMap = _decodeJsonMap(value);
        if (alertMap != null) {
          alertMap['synced'] = true;
          await box.put(alertId, jsonEncode(alertMap));
          debugPrint('✅ Alert marked as synced: $alertId');
        }
      }
    } catch (e) {
      debugPrint('❌ Mark synced error: $e');
    }
  }

  /// Delete alert
  static Future<void> deleteAlert(String alertId) async {
    try {
      final box = Hive.box<String>(alertBoxName);
      await box.delete(alertId);
      debugPrint('🗑️ Alert deleted: $alertId');
    } catch (e) {
      debugPrint('❌ Delete alert error: $e');
    }
  }

  // ==================== USER DATA & SETTINGS ====================

  /// Save user data
  static Future<void> saveUser(String userId, Map<String, dynamic> userData) async {
    try {
      final box = Hive.box<String>(userBoxName);
      await box.put(userId, jsonEncode(userData));
      debugPrint('💾 User data saved locally');
    } catch (e) {
      debugPrint('❌ Save user error: $e');
    }
  }

  /// Get user data
  static Future<Map<String, dynamic>?> getUser(String userId) async {
    try {
      final box = Hive.box<String>(userBoxName);
      final value = box.get(userId);
      if (value != null) return _decodeJsonMap(value);
      return null;
    } catch (e) {
      debugPrint('❌ Get user error: $e');
      return null;
    }
  }

  /// Save setting
  static Future<void> saveSetting(String key, String value) async {
    try {
      final box = Hive.box<String>(settingsBoxName);
      await box.put(key, value);
    } catch (e) {
      debugPrint('❌ Save setting error: $e');
    }
  }

  /// Get setting
  static Future<String?> getSetting(String key) async {
    try {
      final box = Hive.box<String>(settingsBoxName);
      return box.get(key);
    } catch (e) {
      debugPrint('❌ Get setting error: $e');
      return null;
    }
  }

  // ==================== REUSABLE OFFLINE QUEUE FOUNDATION ====================
  // Supports: incident reports, media attachments, relief requests, damage assessments, recovery tasks

  /// Enqueue an item for offline synchronization with full state tracking
  static Future<void> enqueueOfflineItem({
    required String type, // 'incident_report', 'media_attachment', 'relief_request', 'damage_assessment', 'recovery_task'
    required String id,
    required Map<String, dynamic> payload,
    String status = 'PENDING', // 'PENDING', 'SYNCING', 'SYNCED', 'FAILED'
    Map<String, dynamic>? initialChannelStatuses,
  }) async {
    try {
      final box = Hive.box<String>(offlineQueueBoxName);
      final queueItem = {
        'id': id,
        'type': type,
        'payload': payload,
        'status': status,
        'queued_at': DateTime.now().toUtc().toIso8601String(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'attempts': 0,
        'last_error': null,
        'is_permanent_failure': false,
        'channels': initialChannelStatuses ?? {
          'backend_sync': {'status': 'PENDING', 'updated_at': DateTime.now().toUtc().toIso8601String()},
          'fcm_push': {'status': 'AWAITING_SYNC', 'updated_at': DateTime.now().toUtc().toIso8601String()},
          'cellular_sms': {'status': 'NOT_ATTEMPTED', 'updated_at': DateTime.now().toUtc().toIso8601String()},
        },
      };
      await box.put(id, jsonEncode(queueItem));
      debugPrint('📦 Enqueued offline item: $type ($id) [Status: $status]');

      // Also persist to authoritative incident store if this is an incident
      if (type == 'incident_report') {
        await saveIncidentRecord(
          clientIncidentId: id,
          incidentData: payload,
          initialChannelStatuses: queueItem['channels'] as Map<String, dynamic>?,
        );
      }
    } catch (e) {
      debugPrint('❌ Enqueue offline item error: $e');
    }
  }

  /// Get single item from offline queue
  static Future<Map<String, dynamic>?> getOfflineQueueItem(String id) async {
    try {
      final box = Hive.box<String>(offlineQueueBoxName);
      final raw = box.get(id);
      if (raw != null) return _decodeJsonMap(raw);
    } catch (e) {
      debugPrint('❌ Get offline item error: $e');
    }
    return null;
  }

  /// Update state, status, attempts, or error for an offline queue item
  static Future<void> updateOfflineItem({
    required String id,
    String? status,
    int? attempts,
    String? error,
    bool? isPermanentFailure,
    Map<String, dynamic>? updatedPayload,
    String? channel,
    String? channelStatus,
    String? channelDetails,
  }) async {
    try {
      final box = Hive.box<String>(offlineQueueBoxName);
      final raw = box.get(id);
      if (raw == null) return;
      final item = _decodeJsonMap(raw);
      if (item == null) return;

      if (status != null) item['status'] = status;
      if (attempts != null) item['attempts'] = attempts;
      if (error != null) item['last_error'] = error;
      if (isPermanentFailure != null) item['is_permanent_failure'] = isPermanentFailure;
      if (updatedPayload != null) item['payload'] = updatedPayload;
      if (channel != null && channelStatus != null) {
        final channels = (item['channels'] as Map<String, dynamic>?) ?? {};
        channels[channel] = {
          'status': channelStatus,
          'details': channelDetails,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        };
        item['channels'] = channels;
      }
      item['updated_at'] = DateTime.now().toUtc().toIso8601String();

      await box.put(id, jsonEncode(item));
      debugPrint('🔄 Updated offline item $id -> Status: ${item['status']}, Attempts: ${item['attempts']}');

      // Also update authoritative channel store
      if (channel != null && channelStatus != null) {
        await updateChannelStatus(
          clientIncidentId: id,
          channel: channel,
          status: channelStatus,
          details: channelDetails,
        );
      }
    } catch (e) {
      debugPrint('❌ Update offline item error: $e');
    }
  }

  /// Get all items of a specific type (or all if type is null)
  static Future<List<Map<String, dynamic>>> getOfflineQueueItems([String? type]) async {
    try {
      final box = Hive.box<String>(offlineQueueBoxName);
      final items = <Map<String, dynamic>>[];
      for (var val in box.values) {
        final decoded = _decodeJsonMap(val);
        if (decoded != null) {
          if (type == null || decoded['type'] == type) {
            items.add(decoded);
          }
        }
      }
      return items;
    } catch (e) {
      debugPrint('❌ Get offline queue items error: $e');
      return [];
    }
  }

  /// Get items eligible for sync (status != 'SYNCED', not permanent failure, attempts < maxRetries)
  static Future<List<Map<String, dynamic>>> getPendingOfflineQueueItems({
    String? type,
    int maxRetries = 5,
  }) async {
    try {
      final all = await getOfflineQueueItems(type);
      return all.where((item) {
        final status = item['status']?.toString() ?? 'PENDING';
        final isPermanent = item['is_permanent_failure'] == true;
        final attempts = (item['attempts'] as num?)?.toInt() ?? 0;
        return status != 'SYNCED' && !isPermanent && attempts < maxRetries;
      }).toList();
    } catch (e) {
      debugPrint('❌ Get pending offline queue error: $e');
      return [];
    }
  }

  /// Get queue telemetry summary
  static Future<Map<String, int>> getQueueSummary([String? type]) async {
    try {
      final items = await getOfflineQueueItems(type);
      int pending = 0;
      int syncing = 0;
      int synced = 0;
      int failed = 0;

      for (var item in items) {
        final status = item['status']?.toString() ?? 'PENDING';
        final isPermanent = item['is_permanent_failure'] == true;
        if (isPermanent || status == 'FAILED') {
          failed++;
        } else if (status == 'SYNCING') {
          syncing++;
        } else if (status == 'SYNCED') {
          synced++;
        } else {
          pending++;
        }
      }

      return {
        'total': items.length,
        'pending': pending,
        'syncing': syncing,
        'synced': synced,
        'failed': failed,
      };
    } catch (_) {
      return {'total': 0, 'pending': 0, 'syncing': 0, 'synced': 0, 'failed': 0};
    }
  }

  /// Remove item from offline queue once synced
  static Future<void> dequeueOfflineItem(String id) async {
    try {
      final box = Hive.box<String>(offlineQueueBoxName);
      await box.delete(id);
      debugPrint('✅ Dequeued offline item: $id');
    } catch (e) {
      debugPrint('❌ Dequeue offline item error: $e');
    }
  }

  /// Mark offline item as SYNCED without deleting it from the write-ahead log
  static Future<void> markOfflineItemSynced(String id, {String? serverId}) async {
    try {
      final box = Hive.box<String>(offlineQueueBoxName);
      final raw = box.get(id);
      if (raw != null) {
        final item = _decodeJsonMap(raw);
        if (item != null) {
          item['status'] = 'SYNCED';
          item['server_id'] = serverId;
          item['synced_at'] = DateTime.now().toUtc().toIso8601String();
          item['updated_at'] = DateTime.now().toUtc().toIso8601String();
          final channels = (item['channels'] as Map<String, dynamic>?) ?? {};
          channels['backend_sync'] = {
            'status': 'SYNCED',
            'details': serverId != null ? 'Server ID: $serverId' : 'Acknowledged',
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          };
          item['channels'] = channels;
          await box.put(id, jsonEncode(item));
          debugPrint('✅ Offline item marked as SYNCED: $id');
        }
      }

      // Also update authoritative channel store
      await updateChannelStatus(
        clientIncidentId: id,
        channel: 'backend_sync',
        status: 'SYNCED',
        details: serverId != null ? 'Server ID: $serverId' : 'Acknowledged',
      );
    } catch (e) {
      debugPrint('❌ Mark offline item synced error: $e');
    }
  }

  // ==================== AUTHORITATIVE INCIDENT-FIRST PERSISTENCE ====================

  /// Save full incident record authoritatively before any network or SMS attempt (Incident-First Persistence)
  static Future<void> saveIncidentRecord({
    required String clientIncidentId,
    required Map<String, dynamic> incidentData,
    Map<String, dynamic>? initialChannelStatuses,
  }) async {
    try {
      if (!Hive.isBoxOpen(incidentStoreBoxName)) return;
      final box = Hive.box<String>(incidentStoreBoxName);
      final existingRaw = box.get(clientIncidentId);
      Map<String, dynamic> channels = initialChannelStatuses ?? {
        'backend_sync': {'status': 'PENDING', 'updated_at': DateTime.now().toUtc().toIso8601String()},
        'fcm_push': {'status': 'AWAITING_SYNC', 'updated_at': DateTime.now().toUtc().toIso8601String()},
        'cellular_sms': {'status': 'NOT_ATTEMPTED', 'updated_at': DateTime.now().toUtc().toIso8601String()},
      };

      if (existingRaw != null) {
        final existing = _decodeJsonMap(existingRaw);
        if (existing != null && existing['channels'] != null) {
          channels = Map<String, dynamic>.from(existing['channels'] as Map);
        }
      }

      final record = {
        'client_incident_id': clientIncidentId,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'incident': incidentData,
        'channels': channels,
      };
      await box.put(clientIncidentId, jsonEncode(record));
      debugPrint('🛡️ Incident-First Record saved locally: $clientIncidentId');
    } catch (e) {
      debugPrint('❌ Save incident record error: $e');
    }
  }

  /// Get authoritative stored incident record
  static Future<Map<String, dynamic>?> getIncidentRecord(String clientIncidentId) async {
    try {
      if (!Hive.isBoxOpen(incidentStoreBoxName)) return null;
      final box = Hive.box<String>(incidentStoreBoxName);
      final raw = box.get(clientIncidentId);
      if (raw != null) return _decodeJsonMap(raw);
    } catch (e) {
      debugPrint('❌ Get incident record error: $e');
    }
    return null;
  }

  /// Get all stored incident records
  static Future<List<Map<String, dynamic>>> getAllIncidentRecords() async {
    try {
      if (!Hive.isBoxOpen(incidentStoreBoxName)) return [];
      final box = Hive.box<String>(incidentStoreBoxName);
      final list = <Map<String, dynamic>>[];
      for (final val in box.values) {
        final decoded = _decodeJsonMap(val);
        if (decoded != null) list.add(decoded);
      }
      return list;
    } catch (e) {
      debugPrint('❌ Get all incident records error: $e');
      return [];
    }
  }

  /// Update channel status independently without deleting or overwriting the original incident
  static Future<void> updateChannelStatus({
    required String clientIncidentId,
    required String channel, // 'backend_sync', 'fcm_push', 'cellular_sms'
    required String status,
    String? details,
  }) async {
    try {
      if (!Hive.isBoxOpen(incidentStoreBoxName)) return;
      final box = Hive.box<String>(incidentStoreBoxName);
      final raw = box.get(clientIncidentId);
      if (raw != null) {
        final record = _decodeJsonMap(raw);
        if (record != null) {
          final channels = (record['channels'] as Map<String, dynamic>?) ?? {};
          channels[channel] = {
            'status': status,
            'details': details,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          };
          record['channels'] = channels;
          record['updated_at'] = DateTime.now().toUtc().toIso8601String();
          await box.put(clientIncidentId, jsonEncode(record));
          debugPrint('📡 Channel status updated for $clientIncidentId: $channel -> $status');
        }
      }
    } catch (e) {
      debugPrint('❌ Update channel status error: $e');
    }
  }

  // ==================== CACHE STORE FOR READ-ONLY TELEMETRY ====================

  /// Save cached telemetry data (e.g. shelters, weather, risk zones, CAP alerts)
  static Future<void> cacheData(String key, dynamic data) async {
    try {
      final box = Hive.box<String>(cacheBoxName);
      await box.put(key, jsonEncode({
        'cached_at': DateTime.now().toUtc().toIso8601String(),
        'data': data,
      }));
    } catch (e) {
      debugPrint('❌ Cache save error: $e');
    }
  }

  /// Retrieve cached telemetry data
  static Future<dynamic> getCachedData(String key) async {
    try {
      final box = Hive.box<String>(cacheBoxName);
      final raw = box.get(key);
      if (raw != null) {
        final decoded = _decodeJsonMap(raw);
        return decoded?['data'];
      }
      return null;
    } catch (e) {
      debugPrint('❌ Cache read error: $e');
      return null;
    }
  }

  /// Generic cache helper saving items into the disaster_cache store
  static Future<void> saveCachedItem(String boxName, String key, dynamic data) async {
    await cacheData(key, data);
  }

  /// Generic cache helper retrieving typed items from the disaster_cache store
  static Future<T?> getCachedItem<T>(String boxName, String key) async {
    final res = await getCachedData(key);
    if (res is T) return res;
    return null;
  }

  /// Clear all data
  static Future<void> clearAll() async {
    try {
      await Hive.box<String>(alertBoxName).clear();
      await Hive.box<String>(userBoxName).clear();
      await Hive.box<String>(settingsBoxName).clear();
      await Hive.box<String>(offlineQueueBoxName).clear();
      await Hive.box<String>(cacheBoxName).clear();
      debugPrint('🧹 All local storage and cache cleared');
    } catch (e) {
      debugPrint('❌ Clear error: $e');
    }
  }

  // ==================== CUSTOM BACKEND URL PERSISTENCE ====================

  /// Get custom saved Express API URL from local settings
  static Future<String?> getCustomExpressUrl() async {
    try {
      final box = Hive.box<String>(settingsBoxName);
      return box.get('custom_express_url');
    } catch (_) {
      return null;
    }
  }

  /// Get custom saved SIH/FastAPI URL from local settings
  static Future<String?> getCustomSihUrl() async {
    try {
      final box = Hive.box<String>(settingsBoxName);
      return box.get('custom_sih_url');
    } catch (_) {
      return null;
    }
  }

  /// Persist custom backend URLs (used for physical device LAN testing)
  static Future<void> saveCustomBackendUrls({String? expressUrl, String? sihUrl}) async {
    try {
      final box = Hive.box<String>(settingsBoxName);
      if (expressUrl != null && expressUrl.trim().isNotEmpty) {
        await box.put('custom_express_url', expressUrl.trim());
      } else if (expressUrl != null) {
        await box.delete('custom_express_url');
      }
      if (sihUrl != null && sihUrl.trim().isNotEmpty) {
        await box.put('custom_sih_url', sihUrl.trim());
      } else if (sihUrl != null) {
        await box.delete('custom_sih_url');
      }
      debugPrint('💾 Persisted custom backend URLs: express=$expressUrl, sih=$sihUrl');
    } catch (e) {
      debugPrint('❌ Save custom URLs error: $e');
    }
  }

  /// Clear custom backend URLs (restores compile-time / default values)
  static Future<void> clearCustomBackendUrls() async {
    try {
      final box = Hive.box<String>(settingsBoxName);
      await box.delete('custom_express_url');
      await box.delete('custom_sih_url');
      debugPrint('🧹 Cleared custom backend URLs');
    } catch (e) {
      debugPrint('❌ Clear custom URLs error: $e');
    }
  }

  /// Safe JSON decode helper supporting JSON string or legacy toString()
  static Map<String, dynamic>? _decodeJsonMap(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      // Legacy fallback
      try {
        final cleaned = raw.replaceFirst('{', '').replaceFirst(RegExp(r'}$'), '');
        final map = <String, dynamic>{};
        final pairs = cleaned.split(', ');
        for (var pair in pairs) {
          final parts = pair.split(': ');
          if (parts.length == 2) {
            final key = parts[0].replaceAll(RegExp("[\"']"), '').trim();
            final value = parts[1].replaceAll(RegExp("[\"']"), '').trim();
            map[key] = value;
          }
        }
        return map;
      } catch (_) {}
    }
    return null;
  }
}
