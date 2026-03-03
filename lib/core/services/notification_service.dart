import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final _supabase = Supabase.instance.client;
  RealtimeChannel? _channel;
  
  // Getter public pour accéder au client Supabase
  SupabaseClient get supabase => _supabase;
  
  final List<Map<String, dynamic>> _notifications = [];
  final List<Function(Map<String, dynamic>)> _listeners = [];

  List<Map<String, dynamic>> get notifications => List.unmodifiable(_notifications);

  /// Initialize notification service and subscribe to realtime updates
  Future<void> initialize(String userId) async {
    try {
      // Load existing notifications from database
      await _loadNotifications(userId);

      // Subscribe to realtime notifications
      _channel = _supabase.channel('notifications:$userId')
        ..onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) {
            final notification = payload.newRecord;
            _addNotification(notification);
          },
        )
        ..onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) {
            final notification = payload.newRecord;
            _updateNotification(notification);
          },
        )
        ..subscribe();

      debugPrint('Notification service initialized for user: $userId');
    } catch (e) {
      debugPrint('Error initializing notification service: $e');
    }
  }

  /// Load notifications from database
  Future<void> _loadNotifications(String userId) async {
    try {
      final data = await _supabase
          .from('notifications')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(50);

      _notifications.clear();
      _notifications.addAll(List<Map<String, dynamic>>.from(data));
    } catch (e) {
      debugPrint('Error loading notifications: $e');
    }
  }

  /// Add new notification
  void _addNotification(Map<String, dynamic> notification) {
    _notifications.insert(0, notification);
    _notifyListeners(notification);
  }

  /// Update existing notification
  void _updateNotification(Map<String, dynamic> notification) {
    final index = _notifications.indexWhere((n) => n['id'] == notification['id']);
    if (index != -1) {
      _notifications[index] = notification;
    }
  }

  /// Add listener for new notifications
  void addListener(Function(Map<String, dynamic>) listener) {
    _listeners.add(listener);
  }

  /// Remove listener
  void removeListener(Function(Map<String, dynamic>) listener) {
    _listeners.remove(listener);
  }

  /// Notify all listeners
  void _notifyListeners(Map<String, dynamic> notification) {
    for (var listener in _listeners) {
      listener(notification);
    }
  }

  /// Mark notification as read
  Future<void> markAsRead(String notificationId) async {
    try {
      await _supabase.from('notifications').update({
        'is_read': true,
        'read_at': DateTime.now().toIso8601String(),
      }).eq('id', notificationId);

      final index = _notifications.indexWhere((n) => n['id'] == notificationId);
      if (index != -1) {
        _notifications[index]['is_read'] = true;
        _notifications[index]['read_at'] = DateTime.now().toIso8601String();
      }
    } catch (e) {
      debugPrint('Error marking notification as read: $e');
    }
  }

  /// Mark all notifications as read
  Future<void> markAllAsRead(String userId) async {
    try {
      await _supabase.from('notifications').update({
        'is_read': true,
        'read_at': DateTime.now().toIso8601String(),
      }).eq('user_id', userId).eq('is_read', false);

      for (var notification in _notifications) {
        if (notification['is_read'] == false) {
          notification['is_read'] = true;
          notification['read_at'] = DateTime.now().toIso8601String();
        }
      }
    } catch (e) {
      debugPrint('Error marking all notifications as read: $e');
    }
  }

  /// Delete notification
  Future<void> deleteNotification(String notificationId) async {
    try {
      await _supabase.from('notifications').delete().eq('id', notificationId);
      _notifications.removeWhere((n) => n['id'] == notificationId);
    } catch (e) {
      debugPrint('Error deleting notification: $e');
    }
  }

  /// Get unread notification count
  int get unreadCount => _notifications.where((n) => n['is_read'] == false).length;

  /// Create notification (for testing or system use)
  static Future<void> createNotification({
    required String userId,
    required String title,
    required String message,
    String type = 'info',
    Map<String, dynamic>? data,
  }) async {
    try {
      await Supabase.instance.client.from('notifications').insert({
        'user_id': userId,
        'title': title,
        'message': message,
        'type': type,
        'data': data,
        'is_read': false,
        'created_at': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Error creating notification: $e');
    }
  }

  /// Dispose and cleanup
  void dispose() {
    _channel?.unsubscribe();
    _listeners.clear();
    _notifications.clear();
  }
}
