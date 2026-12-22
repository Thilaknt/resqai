import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'api_service.dart';
import '../repositories/disaster_repository.dart';

enum RealtimeConnectionStatus { disconnected, connecting, connected }

/// RealtimeService provides WebSocket streaming from the SIH backend (/api/ws)
/// with an automatic, resilient REST polling fallback to ensure zero data loss
/// in flaky mobile network environments.
class RealtimeService {
  static final RealtimeService _instance = RealtimeService._internal();
  factory RealtimeService() => _instance;
  RealtimeService._internal();

  static const int maxReconnectAttempts = 3;

  WebSocket? _socket;
  RealtimeConnectionStatus _status = RealtimeConnectionStatus.disconnected;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  int _reconnectAttempts = 0;
  bool _isDisposed = false;

  final _statusController = StreamController<RealtimeConnectionStatus>.broadcast();
  final _assignmentEventController = StreamController<Map<String, dynamic>>.broadcast();
  final _incidentEventController = StreamController<Map<String, dynamic>>.broadcast();

  Stream<RealtimeConnectionStatus> get statusStream => _statusController.stream;
  Stream<Map<String, dynamic>> get assignmentEvents => _assignmentEventController.stream;
  Stream<Map<String, dynamic>> get incidentEvents => _incidentEventController.stream;
  RealtimeConnectionStatus get status => _status;
  bool get isConnected => _status == RealtimeConnectionStatus.connected;
  int get reconnectAttempts => _reconnectAttempts;
  bool get isPollingFallback => _reconnectAttempts >= maxReconnectAttempts;

  void resetReconnectAttempts() {
    _reconnectAttempts = 0;
  }

  /// Establish WebSocket connection
  void connect() {
    if (kIsWeb) {
      // In web, rely on the clean REST polling fallback
      _setStatus(RealtimeConnectionStatus.disconnected);
      return;
    }

    if (_status == RealtimeConnectionStatus.connected || _status == RealtimeConnectionStatus.connecting) {
      return;
    }

    _isDisposed = false;
    _setStatus(RealtimeConnectionStatus.connecting);

    try {
      final base = ApiService.sihBaseUrl;
      final wsBase = base.replaceFirst('http://', 'ws://').replaceFirst('https://', 'wss://');
      final wsUrl = '$wsBase/ws';
      debugPrint('🔌 Connecting Realtime WebSocket: $wsUrl');

      WebSocket.connect(wsUrl).then((ws) {
        if (_isDisposed) {
          ws.close();
          return;
        }

        _socket = ws;
        _setStatus(RealtimeConnectionStatus.connected);
        _reconnectAttempts = 0;
        _startHeartbeat();

        ws.listen(
          (message) {
            _handleMessage(message);
          },
          onDone: () {
            debugPrint('🔌 WebSocket closed by server');
            _onDisconnected();
          },
          onError: (error) {
            debugPrint('⚠️ WebSocket error: $error');
            _onDisconnected();
          },
          cancelOnError: true,
        );
      }).catchError((err) {
        debugPrint('⚠️ Failed to establish WebSocket connection: $err');
        _onDisconnected();
      });
    } catch (e) {
      debugPrint('⚠️ Exception initiating WebSocket: $e');
      _onDisconnected();
    }
  }

  void _handleMessage(dynamic raw) {
    try {
      if (raw == 'pong') return;
      final data = jsonDecode(raw.toString());
      if (data is Map<String, dynamic>) {
        final event = data['event']?.toString() ?? '';
        if (event.startsWith('assignment.')) {
          _assignmentEventController.add(data);
        } else if (event.startsWith('incident.')) {
          _incidentEventController.add(data);
        }
      }
    } catch (e) {
      debugPrint('⚠️ Error parsing WebSocket message: $e');
    }
  }

  void _startHeartbeat() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      if (_status == RealtimeConnectionStatus.connected && _socket != null) {
        try {
          _socket!.add('ping');
        } catch (_) {
          _onDisconnected();
        }
      }
    });
  }

  void _onDisconnected() {
    _pingTimer?.cancel();
    _socket = null;
    _setStatus(RealtimeConnectionStatus.disconnected);
    if (!_isDisposed) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    if (_reconnectAttempts >= maxReconnectAttempts) {
      debugPrint('🛑 WebSocket reconnect threshold ($maxReconnectAttempts) reached. Active REST polling active; scheduling background connectivity probe.');
      _setStatus(RealtimeConnectionStatus.disconnected);
      // Periodic background probe to detect when Wi-Fi or mobile data connectivity returns
      _reconnectTimer = Timer(const Duration(seconds: 20), () {
        if (!_isDisposed) {
          ApiService.isBackendReachable().then((reachable) {
            if (reachable && !_isDisposed) {
              debugPrint('🌐 Backend reachability restored via probe. Re-establishing realtime connection & syncing queue.');
              _reconnectAttempts = 0;
              connect();
              const DisasterRepository().syncOfflineQueue();
            } else if (!_isDisposed) {
              _scheduleReconnect();
            }
          }).catchError((_) {
            if (!_isDisposed) _scheduleReconnect();
          });
        }
      });
      return;
    }
    final delaySeconds = (_reconnectAttempts < 5) ? (2 * (_reconnectAttempts + 1)) : 15;
    _reconnectAttempts++;
    debugPrint('⏳ Scheduling WebSocket reconnect in ${delaySeconds}s (attempt $_reconnectAttempts/$maxReconnectAttempts)');

    _reconnectTimer = Timer(Duration(seconds: delaySeconds), () {
      if (!_isDisposed) connect();
    });
  }

  void _setStatus(RealtimeConnectionStatus newStatus) {
    final previous = _status;
    _status = newStatus;
    if (!_statusController.isClosed) {
      _statusController.add(newStatus);
    }
    // When connectivity is restored, trigger automatic synchronization of offline queue
    if (newStatus == RealtimeConnectionStatus.connected && previous != RealtimeConnectionStatus.connected) {
      debugPrint('🌐 Realtime connection restored: triggering automatic offline queue sync');
      const DisasterRepository().syncOfflineQueue();
    }
  }

  void disconnect() {
    _isDisposed = true;
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
    _setStatus(RealtimeConnectionStatus.disconnected);
  }

  void dispose() {
    disconnect();
    _statusController.close();
    _assignmentEventController.close();
    _incidentEventController.close();
  }
}
