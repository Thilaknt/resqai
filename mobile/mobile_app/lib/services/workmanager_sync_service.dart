import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';
import 'local_storage_service.dart';
import 'api_service.dart';
import '../repositories/disaster_repository.dart';

/// Top-level callback dispatcher required by WorkManager for background isolate execution
@pragma('vm:entry-point')
void callbackDispatcher() {
  WidgetsFlutterBinding.ensureInitialized();
  Workmanager().executeTask((task, inputData) async {
    debugPrint('⏰ Android WorkManager background execution triggered: $task');
    try {
      switch (task) {
        case WorkmanagerSyncService.periodicSyncTaskName:
        case WorkmanagerSyncService.immediateSyncTaskName:
        case Workmanager.iOSBackgroundTask:
          final result = await WorkmanagerSyncService.runBackgroundSync();
          return result;
        default:
          debugPrint('ℹ️ Unknown WorkManager task: $task');
          return true;
      }
    } catch (e) {
      debugPrint('❌ WorkManager task exception: $e');
      return false;
    }
  });
}

/// Service managing Android WorkManager persistent background synchronization
/// Provides battery-conscious, idempotent offline queue reconciliation with network constraints.
class WorkmanagerSyncService {
  static const String periodicSyncTaskName = 'com.example.mobile_app.periodic_sync';
  static const String immediateSyncTaskName = 'com.example.mobile_app.immediate_sync';
  static const String uniquePeriodicWorkName = 'resq_ai_background_periodic_sync';
  static const String uniqueImmediateWorkName = 'resq_ai_background_immediate_sync';

  static bool _isInitialized = false;

  /// Initialize WorkManager with the top-level callback dispatcher
  static Future<void> initialize() async {
    // WorkManager is primarily an Android & iOS background execution framework
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      debugPrint('ℹ️ WorkManager skipped: platform is not Android or iOS.');
      return;
    }

    if (_isInitialized) return;

    try {
      await Workmanager().initialize(
        callbackDispatcher,
        isInDebugMode: kDebugMode,
      );
      _isInitialized = true;
      debugPrint('✅ WorkManager successfully initialized.');

      // Register periodic background synchronization
      await schedulePeriodicSync();
    } catch (e) {
      debugPrint('⚠️ WorkManager initialization warning: $e');
    }
  }

  /// Schedule periodic background synchronization with network constraints
  /// IMPORTANT: Android WorkManager enforces a minimum 15-minute interval for periodic tasks.
  /// Execution timing is controlled by Android OS battery optimization and Doze mode policies.
  static Future<void> schedulePeriodicSync() async {
    if (!_isInitialized) return;

    try {
      await Workmanager().registerPeriodicTask(
        uniquePeriodicWorkName,
        periodicSyncTaskName,
        frequency: const Duration(minutes: 15),
        constraints: Constraints(
          networkType: NetworkType.connected,
          requiresBatteryNotLow: false,
          requiresCharging: false,
          requiresDeviceIdle: false,
          requiresStorageNotLow: false,
        ),
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(minutes: 5),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
      debugPrint('⏰ WorkManager periodic sync scheduled (NetworkType.connected, 15m min interval).');
    } catch (e) {
      debugPrint('⚠️ Register periodic sync warning: $e');
    }
  }

  /// Trigger a one-off background sync task when an incident is queued offline.
  /// Uses a fixed unique work name (uniqueImmediateWorkName) with ExistingWorkPolicy.replace
  /// to ensure multiple queued offline incidents collapse into a single coalesced background job
  /// rather than churning Android's JobScheduler with duplicate tasks.
  static Future<void> triggerImmediateSync() async {
    if (!_isInitialized) return;

    try {
      await Workmanager().registerOneOffTask(
        uniqueImmediateWorkName,
        immediateSyncTaskName,
        constraints: Constraints(
          networkType: NetworkType.connected,
        ),
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(seconds: 30),
        existingWorkPolicy: ExistingWorkPolicy.replace,
      );
      debugPrint('🚀 WorkManager coalesced one-off background sync registered: $uniqueImmediateWorkName');
    } catch (e) {
      debugPrint('⚠️ Register one-off sync warning: $e');
    }
  }

  /// Core idempotent background synchronization routine executed inside background isolate
  static Future<bool> runBackgroundSync() async {
    try {
      debugPrint('🔄 WorkManager: Starting background offline queue reconciliation...');
      
      // 1. Initialize local storage in background isolate if needed
      await LocalStorageService.initialize();

      // 2. Inspect pending items
      final pending = await LocalStorageService.getPendingOfflineQueueItems();
      if (pending.isEmpty) {
        debugPrint('✅ WorkManager: Offline queue is empty. Nothing to synchronize.');
        return true;
      }

      debugPrint('📦 WorkManager: Found ${pending.length} pending offline item(s). Probing reachability...');

      // 3. Confirm backend reachability before consuming battery / network resources
      final isHealthy = await ApiService.isBackendReachable();
      if (!isHealthy) {
        debugPrint('⚠️ WorkManager: Backend unreachable. WorkManager will retry according to backoff policy.');
        return false; // Tells Android WorkManager to retry with backoff
      }

      // 4. Perform idempotent FIFO synchronization
      const repo = DisasterRepository();
      final syncedCount = await repo.syncOfflineQueue();
      debugPrint('🎯 WorkManager: Background sync completed. Successfully synced: $syncedCount item(s).');

      return true;
    } catch (e) {
      debugPrint('❌ WorkManager background sync error: $e');
      return false;
    }
  }
}
