import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:yiika_app/core/services/notification_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/services/user_mode_service.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _notificationService = NotificationService();
  List<Map<String, dynamic>> _notifications = [];

  @override
  void initState() {
    super.initState();
    _loadNotifications();
    _notificationService.addListener(_onNewNotification);
  }

  @override
  void dispose() {
    _notificationService.removeListener(_onNewNotification);
    super.dispose();
  }

  void _onNewNotification(Map<String, dynamic> notification) {
    if (mounted) {
      setState(() {
        _notifications = _notificationService.notifications;
      });
      
      // Show snackbar for new notification
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(notification['title'] ?? 'Nouvelle notification'),
          duration: const Duration(seconds: 3),
          action: SnackBarAction(
            label: 'Voir',
            onPressed: () {
              _handleNotificationTap(notification);
            },
          ),
        ),
      );
    }
  }

  void _loadNotifications() {
    setState(() {
      _notifications = _notificationService.notifications;
    });
  }

  Future<void> _markAsRead(String notificationId) async {
    await _notificationService.markAsRead(notificationId);
    _loadNotifications();
  }

  Future<void> _markAllAsRead() async {
    final userId = await _getUserId();
    if (userId != null) {
      await _notificationService.markAllAsRead(userId);
      _loadNotifications();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Toutes les notifications ont été marquées comme lues')),
        );
      }
    }
  }

  Future<void> _deleteNotification(String notificationId) async {
    await _notificationService.deleteNotification(notificationId);
    _loadNotifications();
  }

  Future<String?> _getUserId() async {
    try {
      final user = _notificationService.supabase.auth.currentUser;
      return user?.id;
    } catch (e) {
      return null;
    }
  }

  void _handleNotificationTap(Map<String, dynamic> notification) {
    final type = notification['type'] as String?;
    final data = notification['data'] as Map<String, dynamic>?;

    // Mark as read
    if (notification['is_read'] == false) {
      _markAsRead(notification['id']);
    }

    // Navigate based on notification type
    switch (type) {
      case 'order':
        if (data?['order_id'] != null) {
          context.push('/order/${data!['order_id']}');
        }
        break;
      case 'vendor_order':
        if (data?['order_id'] != null) {
          context.push('/vendor/orders/${data!['order_id']}');
        }
        break;
      case 'message':
        if (data?['conversation_id'] != null) {
          context.push('/chat/${data!['conversation_id']}');
        }
        break;
      case 'product':
        if (data?['product_id'] != null) {
          context.push('/product/${data!['product_id']}');
        }
        break;
      default:
        // Just mark as read, no navigation
        break;
    }
  }

  IconData _getNotificationIcon(String? type) {
    switch (type) {
      case 'order':
      case 'vendor_order':
        return Icons.shopping_bag;
      case 'message':
        return Icons.message;
      case 'product':
        return Icons.inventory_2;
      case 'payment':
        return Icons.payment;
      case 'promotion':
        return Icons.local_offer;
      case 'system':
        return Icons.info;
      default:
        return Icons.notifications;
    }
  }

  Color _getNotificationColor(String? type) {
    switch (type) {
      case 'order':
      case 'vendor_order':
        return AppTheme.statusInfo;
      case 'message':
        return AppTheme.statusSuccess;
      case 'product':
        return AppTheme.primaryColor;
      case 'payment':
        return AppTheme.tertiaryColor;
      case 'promotion':
        return AppTheme.accentColor;
      case 'system':
        return Colors.grey;
      default:
        return AppTheme.statusInfo;
    }
  }

  @override
  Widget build(BuildContext context) {
    final userModeService = UserModeService();
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(userModeService.isVendorMode ? '/vendor' : '/home');
            }
          },
        ),
        actions: [
          if (_notifications.any((n) => n['is_read'] == false))
            IconButton(
              icon: const Icon(Icons.done_all),
              tooltip: 'Tout marquer comme lu',
              onPressed: _markAllAsRead,
            ),
        ],
      ),
      body: _notifications.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.notifications_none,
                    size: 100,
                    color: Colors.grey.shade300,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Aucune notification',
                    style: TextStyle(
                      fontSize: 18,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Vos notifications apparaîtront ici',
                    style: TextStyle(
                      color: Colors.grey.shade500,
                    ),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _notifications.length,
              itemBuilder: (context, index) {
                final notification = _notifications[index];
                final isRead = notification['is_read'] == true;
                final createdAt = DateTime.parse(notification['created_at']);
                final type = notification['type'] as String?;

                return Dismissible(
                  key: Key(notification['id']),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    decoration: BoxDecoration(
                      color: AppTheme.statusError,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.delete,
                      color: Colors.white,
                    ),
                  ),
                  confirmDismiss: (direction) async {
                    return await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Supprimer'),
                        content: const Text('Voulez-vous supprimer cette notification ?'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Annuler'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, true),
                            style: TextButton.styleFrom(foregroundColor: AppTheme.statusError),
                            child: const Text('Supprimer'),
                          ),
                        ],
                      ),
                    );
                  },
                  onDismissed: (direction) {
                    _deleteNotification(notification['id']);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Notification supprimée')),
                    );
                  },
                  child: Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    color: isRead ? null : Colors.blue.shade50,
                    child: InkWell(
                      onTap: () => _handleNotificationTap(notification),
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Icon
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: _getNotificationColor(type).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                _getNotificationIcon(type),
                                color: _getNotificationColor(type),
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 16),

                            // Content
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          notification['title'] ?? 'Notification',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: isRead
                                                ? FontWeight.w500
                                                : FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      if (!isRead)
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: const BoxDecoration(
                                            color: Colors.blue,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    notification['message'] ?? '',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Colors.grey.shade700,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    _formatTime(createdAt),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }

  String _formatTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inMinutes < 1) {
      return 'À l\'instant';
    } else if (difference.inHours < 1) {
      return 'Il y a ${difference.inMinutes} min';
    } else if (difference.inHours < 24) {
      return 'Il y a ${difference.inHours} h';
    } else if (difference.inDays < 7) {
      return 'Il y a ${difference.inDays} j';
    } else {
      return DateFormat('dd/MM/yyyy').format(dateTime);
    }
  }
}
