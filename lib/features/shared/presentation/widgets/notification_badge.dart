import 'package:flutter/material.dart';
import 'package:yiika_app/core/services/notification_service.dart';
import '../../../../core/theme/app_theme.dart';

class NotificationBadge extends StatefulWidget {
  final Widget child;
  
  const NotificationBadge({
    super.key,
    required this.child,
  });

  @override
  State<NotificationBadge> createState() => _NotificationBadgeState();
}

class _NotificationBadgeState extends State<NotificationBadge> {
  final _notificationService = NotificationService();
  int _unreadCount = 0;

  @override
  void initState() {
    super.initState();
    _updateCount();
    _notificationService.addListener(_onNewNotification);
  }

  @override
  void dispose() {
    _notificationService.removeListener(_onNewNotification);
    super.dispose();
  }

  void _onNewNotification(Map<String, dynamic> notification) {
    _updateCount();
  }

  void _updateCount() {
    if (mounted) {
      setState(() {
        _unreadCount = _notificationService.unreadCount;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Badge(
      isLabelVisible: _unreadCount > 0,
      label: Text(
        _unreadCount > 99 ? '99+' : '$_unreadCount',
        style: const TextStyle(fontSize: 10),
      ),
      backgroundColor: AppTheme.accentColor,
      child: widget.child,
    );
  }
}
