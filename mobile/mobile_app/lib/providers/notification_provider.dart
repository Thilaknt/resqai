import 'package:flutter/material.dart';
import '../models/notification_model.dart';
import '../models/assignment_model.dart';
import '../models/incident_report_model.dart';
import '../services/api_service.dart';

class NotificationProvider extends ChangeNotifier {
  List<NotificationModel> _notifications = [];
  int _unreadCount = 0;

  List<NotificationModel> get notifications => _notifications;
  int get unreadCount => _unreadCount;

  /// Add a notification
  void addNotification(NotificationModel notification) {
    _notifications.insert(0, notification);
    if (!notification.isRead) {
      _unreadCount++;
    }
    notifyListeners();
  }

  /// Automatically record and present dispatch assignment to responder
  void notifyDispatchAssignment({required AssignmentModel assignment}) {
    final notif = NotificationModel(
      id: 'notif_${DateTime.now().millisecondsSinceEpoch}',
      userId: assignment.responderId ?? '',
      title: '🚨 Emergency Assignment: ${assignment.incidentType ?? 'Critical Incident'}',
      body: 'Dispatched to ${assignment.incidentLocation ?? 'Emergency Location'}. Status: ${assignment.status}',
      type: 'assignment',
      createdAt: DateTime.now(),
      data: {
        'assignment_id': assignment.id,
        'incident_id': assignment.incidentId,
        'severity': assignment.incidentSeverity,
        'distance_km': assignment.distanceKm,
        'status': assignment.status,
      },
    );
    addNotification(notif);
  }

  /// Automatically record and present new incident alert to admin/command center
  void notifyAdminIncident({required IncidentReportModel incident}) {
    final notif = NotificationModel(
      id: 'notif_inc_${DateTime.now().millisecondsSinceEpoch}',
      userId: 'admin',
      title: '⚠️ New Incident: ${incident.title}',
      body: '${incident.severity} [${incident.source}]: ${incident.description.isNotEmpty ? incident.description : 'Distress report'}',
      type: 'alert',
      createdAt: DateTime.now(),
      data: {
        'incident_id': incident.id,
        'public_incident_id': incident.publicIncidentId,
        'severity': incident.severity,
        'source': incident.source,
        'has_location': incident.hasLocation,
        'is_stale': incident.isLocationStale,
        'status': incident.status,
      },
    );
    addNotification(notif);
  }

  /// Synchronize notification history from backend
  Future<void> fetchServerNotifications({String? recipientUserId, String? token}) async {
    try {
      final list = await ApiService.getNotifications(
        recipientUserId: recipientUserId,
        token: token,
      );
      for (final item in list) {
        final id = item['id']?.toString() ?? '';
        if (id.isNotEmpty && !_notifications.any((n) => n.id == id)) {
          final notif = NotificationModel(
            id: id,
            userId: item['recipient_user_id']?.toString() ?? '',
            title: item['title']?.toString() ?? 'Notification',
            body: item['message']?.toString() ?? '',
            type: (item['notification_type']?.toString().toLowerCase().contains('assign') ?? false)
                ? 'assignment'
                : 'alert',
            createdAt: item['created_at'] != null
                ? DateTime.tryParse(item['created_at'].toString()) ?? DateTime.now()
                : DateTime.now(),
            isRead: item['is_read'] == true,
            data: item,
          );
          _notifications.add(notif);
          if (!notif.isRead) _unreadCount++;
        }
      }
      notifyListeners();
    } catch (e) {
      debugPrint('⚠️ Fetch server notifications note: $e');
    }
  }

  /// Mark notification as read
  void markAsRead(String notificationId) {
    final index = _notifications.indexWhere((n) => n.id == notificationId);
    if (index >= 0 && !_notifications[index].isRead) {
      _notifications[index] = _notifications[index].copyWith(isRead: true);
      _unreadCount--;
      notifyListeners();
    }
  }

  /// Mark all as read
  void markAllAsRead() {
    for (var i = 0; i < _notifications.length; i++) {
      if (!_notifications[i].isRead) {
        _notifications[i] = _notifications[i].copyWith(isRead: true);
      }
    }
    _unreadCount = 0;
    notifyListeners();
  }

  /// Delete notification
  void deleteNotification(String notificationId) {
    final notification = _notifications.firstWhere(
      (n) => n.id == notificationId,
      orElse: () => NotificationModel(
        id: '',
        userId: '',
        title: '',
        body: '',
        type: '',
        createdAt: DateTime.now(),
      ),
    );

    _notifications.removeWhere((n) => n.id == notificationId);
    if (!notification.isRead) {
      _unreadCount--;
    }
    notifyListeners();
  }

  /// Clear all notifications
  void clearAll() {
    _notifications.clear();
    _unreadCount = 0;
    notifyListeners();
  }

  /// Get notifications by type
  List<NotificationModel> getByType(String type) {
    return _notifications.where((n) => n.type == type).toList();
  }
}

