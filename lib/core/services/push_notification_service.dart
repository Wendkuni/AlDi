import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Service de notifications push avancé avec notifications locales
/// Fonctionne même lorsque l'utilisateur est déconnecté de l'app
class PushNotificationService {
  static final PushNotificationService _instance = PushNotificationService._internal();
  factory PushNotificationService() => _instance;
  PushNotificationService._internal();

  final _supabase = Supabase.instance.client;
  final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();
  
  Timer? _vendorReminderTimer;
  Timer? _deliveryReminderTimer;
  Timer? _clientReminderTimer;
  Timer? _inactivityTimer;
  Timer? _backgroundTimer;
  
  RealtimeChannel? _notificationChannel;
  
  static const String _lastOpenKey = 'last_app_open';
  static const String _deviceTokenKey = 'device_push_token';
  static const String _userIdKey = 'push_user_id';
  static const String _userTypeKey = 'push_user_type';
  static const Duration _reminderInterval = Duration(minutes: 5);
  static const Duration _inactivityThreshold = Duration(days: 7);
  
  // Callbacks pour les notifications
  Function(String title, String body, Map<String, dynamic>? data)? onNotification;
  Function(Map<String, dynamic> data)? onNotificationTap;
  
  /// Initialiser le service avec les notifications locales
  Future<void> initialize() async {
    await _updateLastOpenTime();
    await _initializeLocalNotifications();
    await _restoreChecksFromStorage();
    debugPrint('🔔 PushNotificationService initialized');
  }
  
  /// Initialiser les notifications locales
  Future<void> _initializeLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );
    
    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) {
        // Gérer le tap sur la notification
        if (response.payload != null) {
          try {
            final data = jsonDecode(response.payload!) as Map<String, dynamic>;
            onNotificationTap?.call(data);
          } catch (e) {
            debugPrint('Error parsing notification payload: $e');
          }
        }
      },
    );
    
    // Demander la permission sur Android 13+
    await _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }
  
  /// Restaurer les vérifications depuis le stockage (après redémarrage app)
  Future<void> _restoreChecksFromStorage() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString(_userIdKey);
    final userType = prefs.getString(_userTypeKey);
    
    if (userId != null && userType != null) {
      debugPrint('🔔 Restoring checks for user: $userId (type: $userType)');
      
      // Réabonner aux notifications temps réel
      await _subscribeToRealtimeNotifications(userId);
      
      // Redémarrer les vérifications périodiques
      switch (userType) {
        case 'vendor':
        case 'premium_vendor':
          await _startVendorTimers(userId);
          break;
        case 'delivery':
          await _startDeliveryTimers(userId);
          break;
        case 'customer':
          await _startClientTimers(userId);
          break;
      }
    }
  }
  
  /// S'abonner aux notifications en temps réel via Supabase Realtime
  Future<void> _subscribeToRealtimeNotifications(String userId) async {
    // Annuler l'ancien abonnement s'il existe
    _notificationChannel?.unsubscribe();
    
    _notificationChannel = _supabase
        .channel('notifications_$userId')
        .onPostgresChanges(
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
            _showLocalNotification(
              notification['title'] ?? 'Notification',
              notification['message'] ?? '',
              {
                'type': notification['type'],
                'data': notification['data'],
                'notification_id': notification['id'],
              },
            );
          },
        )
        .subscribe();
    
    debugPrint('🔔 Subscribed to realtime notifications for: $userId');
  }
  
  /// Afficher une notification locale
  Future<void> _showLocalNotification(
    String title,
    String body,
    Map<String, dynamic>? data,
  ) async {
    const androidDetails = AndroidNotificationDetails(
      'aldi_notifications',
      'AlDi Notifications',
      channelDescription: 'Notifications de AlDi Marketplace',
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      icon: '@mipmap/ic_launcher',
      color: Color(0xFFFF6B35),
      enableVibration: true,
      playSound: true,
    );
    
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    
    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );
    
    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title,
      body,
      details,
      payload: jsonEncode({'title': title, 'body': body, ...?data}),
    );
    
    // Appeler le callback si défini
    onNotification?.call(title, body, data);
  }
  
  /// Enregistrer le token de l'appareil pour les notifications push
  /// Ce token est conservé même après déconnexion
  Future<void> registerDeviceToken(String token, String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_deviceTokenKey, token);
      
      // Déterminer le type d'appareil
      String deviceType = 'android';
      
      // Enregistrer dans Supabase
      await _supabase.from('user_push_tokens').upsert({
        'user_id': userId,
        'token': token,
        'device_type': deviceType,
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'user_id, token');
      
      debugPrint('🔔 Device token registered for user: $userId');
    } catch (e) {
      debugPrint('Error registering device token: $e');
    }
  }
  
  /// Mettre à jour le timestamp de dernière ouverture
  Future<void> _updateLastOpenTime() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastOpenKey, DateTime.now().toIso8601String());
    
    // Mettre à jour aussi dans la base pour le tracking d'inactivité
    final userId = prefs.getString(_userIdKey);
    if (userId != null) {
      try {
        await _supabase
            .from('users')
            .update({'updated_at': DateTime.now().toIso8601String()})
            .eq('id', userId);
      } catch (e) {
        debugPrint('Error updating last open time: $e');
      }
    }
  }
  
  /// Démarrer les vérifications pour un vendeur
  Future<void> startVendorChecks([String? vendorId]) async {
    final prefs = await SharedPreferences.getInstance();
    String? userId = vendorId;
    
    // Si pas d'ID fourni, essayer de récupérer l'utilisateur connecté
    if (userId == null) {
      final currentUser = _supabase.auth.currentUser;
      userId = currentUser?.id ?? prefs.getString(_userIdKey);
    }
    
    if (userId == null) {
      debugPrint('🔔 No user ID available for vendor checks');
      return;
    }
    
    // Sauvegarder pour restauration après redémarrage
    await prefs.setString(_userIdKey, userId);
    await prefs.setString(_userTypeKey, 'vendor');
    
    await _subscribeToRealtimeNotifications(userId);
    await _startVendorTimers(userId);
    
    debugPrint('🔔 Vendor checks started for: $userId');
  }
  
  Future<void> _startVendorTimers(String vendorId) async {
    _vendorReminderTimer?.cancel();
    
    _vendorReminderTimer = Timer.periodic(_reminderInterval, (_) async {
      await _checkVendorPendingOrders(vendorId);
      await _checkVendorUnreadMessages(vendorId);
    });
    
    // Vérification initiale
    await _checkVendorPendingOrders(vendorId);
    await _checkVendorUnreadMessages(vendorId);
  }
  
  /// Démarrer les vérifications pour un livreur
  Future<void> startDeliveryChecks([String? deliveryPersonId]) async {
    final prefs = await SharedPreferences.getInstance();
    String? userId = deliveryPersonId;
    
    if (userId == null) {
      final currentUser = _supabase.auth.currentUser;
      userId = currentUser?.id ?? prefs.getString(_userIdKey);
    }
    
    if (userId == null) {
      debugPrint('🔔 No user ID available for delivery checks');
      return;
    }
    
    await prefs.setString(_userIdKey, userId);
    await prefs.setString(_userTypeKey, 'delivery');
    
    await _subscribeToRealtimeNotifications(userId);
    await _startDeliveryTimers(userId);
    
    debugPrint('🔔 Delivery checks started for: $userId');
  }
  
  Future<void> _startDeliveryTimers(String deliveryPersonId) async {
    _deliveryReminderTimer?.cancel();
    
    _deliveryReminderTimer = Timer.periodic(_reminderInterval, (_) async {
      await _checkAvailableDeliveries(deliveryPersonId);
    });
    
    // Vérification initiale
    await _checkAvailableDeliveries(deliveryPersonId);
  }
  
  /// Démarrer les vérifications pour un client
  Future<void> startClientChecks([String? clientId]) async {
    final prefs = await SharedPreferences.getInstance();
    String? userId = clientId;
    
    if (userId == null) {
      final currentUser = _supabase.auth.currentUser;
      userId = currentUser?.id ?? prefs.getString(_userIdKey);
    }
    
    if (userId == null) {
      debugPrint('🔔 No user ID available for client checks');
      return;
    }
    
    await prefs.setString(_userIdKey, userId);
    await prefs.setString(_userTypeKey, 'customer');
    
    await _subscribeToRealtimeNotifications(userId);
    await _startClientTimers(userId);
    
    debugPrint('🔔 Client checks started for: $userId');
  }
  
  Future<void> _startClientTimers(String clientId) async {
    _clientReminderTimer?.cancel();
    _inactivityTimer?.cancel();
    
    // Vérifications périodiques pour les événements
    _clientReminderTimer = Timer.periodic(const Duration(minutes: 30), (_) async {
      await _checkFlashSales(clientId);
      await _checkLiveStreams(clientId);
      await _checkNewProducts(clientId);
    });
    
    // Vérification d'inactivité
    _inactivityTimer = Timer.periodic(const Duration(hours: 24), (_) async {
      await _checkClientInactivity(clientId);
    });
    
    // Vérifications initiales
    await _checkFlashSales(clientId);
    await _checkLiveStreams(clientId);
  }
  
  /// Vérifier les commandes en attente pour un vendeur
  Future<void> _checkVendorPendingOrders(String vendorId) async {
    try {
      final pendingOrders = await _supabase
          .from('orders')
          .select('id')
          .eq('vendor_id', vendorId)
          .eq('status', 'pending')
          .count();
      
      if (pendingOrders.count > 0) {
        // Vérifier si on n'a pas déjà notifié récemment
        final recentNotif = await _supabase
            .from('notifications')
            .select('id')
            .eq('user_id', vendorId)
            .eq('type', 'pending_order_reminder')
            .gte('created_at', DateTime.now().subtract(const Duration(minutes: 5)).toIso8601String())
            .maybeSingle();
        
        if (recentNotif == null) {
          await _showLocalNotification(
            '📦 Commandes en attente',
            'Vous avez ${pendingOrders.count} commande${pendingOrders.count > 1 ? 's' : ''} en attente de traitement',
            {'type': 'pending_orders', 'count': pendingOrders.count},
          );
          
          await _createNotificationInDB(
            vendorId,
            'pending_order_reminder',
            '📦 Commandes en attente',
            'Vous avez ${pendingOrders.count} commande${pendingOrders.count > 1 ? 's' : ''} en attente',
          );
        }
      }
    } catch (e) {
      debugPrint('Error checking vendor pending orders: $e');
    }
  }
  
  /// Vérifier les messages non lus pour un vendeur
  Future<void> _checkVendorUnreadMessages(String vendorId) async {
    try {
      final unreadMessages = await _supabase
          .from('messages')
          .select('id, conversation_id')
          .eq('receiver_id', vendorId)
          .eq('is_read', false)
          .count();
      
      if (unreadMessages.count > 0) {
        final recentNotif = await _supabase
            .from('notifications')
            .select('id')
            .eq('user_id', vendorId)
            .eq('type', 'unread_message_reminder')
            .gte('created_at', DateTime.now().subtract(const Duration(minutes: 5)).toIso8601String())
            .maybeSingle();
        
        if (recentNotif == null) {
          await _showLocalNotification(
            '💬 Messages non lus',
            'Vous avez ${unreadMessages.count} message${unreadMessages.count > 1 ? 's' : ''} non lu${unreadMessages.count > 1 ? 's' : ''} de clients',
            {'type': 'unread_messages', 'count': unreadMessages.count},
          );
          
          await _createNotificationInDB(
            vendorId,
            'unread_message_reminder',
            '💬 Messages non lus',
            'Vous avez ${unreadMessages.count} message${unreadMessages.count > 1 ? 's' : ''} non lu${unreadMessages.count > 1 ? 's' : ''}',
          );
        }
      }
    } catch (e) {
      debugPrint('Error checking vendor unread messages: $e');
    }
  }
  
  /// Vérifier les livraisons disponibles pour un livreur
  Future<void> _checkAvailableDeliveries(String deliveryPersonId) async {
    try {
      // Compter les livraisons disponibles
      final availableDeliveries = await _supabase
          .from('delivery_assignments')
          .select('id')
          .eq('status', 'pending')
          .isFilter('delivery_person_id', null)
          .count();
      
      if (availableDeliveries.count > 0) {
        final recentNotif = await _supabase
            .from('notifications')
            .select('id')
            .eq('user_id', deliveryPersonId)
            .eq('type', 'available_delivery_reminder')
            .gte('created_at', DateTime.now().subtract(const Duration(minutes: 5)).toIso8601String())
            .maybeSingle();
        
        if (recentNotif == null) {
          await _showLocalNotification(
            '🚴 Livraisons disponibles',
            '${availableDeliveries.count} livraison${availableDeliveries.count > 1 ? 's' : ''} disponible${availableDeliveries.count > 1 ? 's' : ''} dans votre zone',
            {'type': 'available_deliveries', 'count': availableDeliveries.count},
          );
          
          await _createNotificationInDB(
            deliveryPersonId,
            'available_delivery_reminder',
            '🚴 Livraisons disponibles',
            '${availableDeliveries.count} livraison${availableDeliveries.count > 1 ? 's' : ''} disponible${availableDeliveries.count > 1 ? 's' : ''}',
          );
        }
      }
    } catch (e) {
      debugPrint('Error checking available deliveries: $e');
    }
  }
  
  /// Vérifier les ventes flash pour un client
  Future<void> _checkFlashSales(String clientId) async {
    try {
      final flashSales = await _supabase
          .from('products')
          .select('id, name, discount')
          .gte('discount', 30)
          .eq('is_available', true)
          .limit(5);
      
      if (flashSales.isNotEmpty) {
        final product = flashSales.first;
        await _showLocalNotification(
          '🔥 Vente Flash!',
          '${product['name']} à -${product['discount']}% ! Ne manquez pas cette offre',
          {'type': 'flash_sale', 'product_id': product['id']},
        );
      }
    } catch (e) {
      debugPrint('Error checking flash sales: $e');
    }
  }
  
  /// Vérifier les lives en cours pour un client
  Future<void> _checkLiveStreams(String clientId) async {
    try {
      final liveStreams = await _supabase
          .from('live_streams')
          .select('id, title, vendor_id')
          .eq('is_live', true)
          .limit(3);
      
      if (liveStreams.isNotEmpty) {
        final live = liveStreams.first;
        await _showLocalNotification(
          '🔴 Live en cours!',
          'Un vendeur est en direct: ${live['title'] ?? 'Regardez maintenant!'}',
          {'type': 'live_stream', 'live_id': live['id']},
        );
      }
    } catch (e) {
      debugPrint('Error checking live streams: $e');
    }
  }
  
  /// Vérifier les nouveaux produits pour un client
  Future<void> _checkNewProducts(String clientId) async {
    try {
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      
      final newProducts = await _supabase
          .from('products')
          .select('id, name')
          .gte('created_at', yesterday.toIso8601String())
          .eq('is_available', true)
          .limit(5);
      
      if (newProducts.length >= 3) {
        await _showLocalNotification(
          '✨ Nouveaux produits!',
          '${newProducts.length} nouveaux produits vous attendent. Découvrez-les maintenant!',
          {'type': 'new_products', 'count': newProducts.length},
        );
      }
    } catch (e) {
      debugPrint('Error checking new products: $e');
    }
  }
  
  /// Vérifier l'inactivité d'un client
  Future<void> _checkClientInactivity(String clientId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastOpenStr = prefs.getString(_lastOpenKey);
      
      if (lastOpenStr == null) return;
      
      final lastOpen = DateTime.parse(lastOpenStr);
      final now = DateTime.now();
      final difference = now.difference(lastOpen);
      
      if (difference >= _inactivityThreshold) {
        final messages = _getWelcomeBackMessage(difference.inDays);
        await _showLocalNotification(
          messages['title']!,
          messages['body']!,
          {'type': 'inactivity_reminder'},
        );
        
        await _createNotificationInDB(
          clientId,
          'inactivity_reminder',
          messages['title']!,
          messages['body']!,
        );
      }
    } catch (e) {
      debugPrint('Error checking client inactivity: $e');
    }
  }
  
  /// Messages accrocheurs pour les clients inactifs
  Map<String, String> _getWelcomeBackMessage(int daysInactive) {
    final messages = [
      {
        'title': '😢 Vous nous manquez!',
        'body': 'Cela fait $daysInactive jours qu\'on ne vous a pas vu. Des offres exclusives vous attendent!',
      },
      {
        'title': '🎁 Surprise pour vous!',
        'body': 'Hey! AlDi a plein de nouveautés depuis votre dernière visite. Venez voir!',
      },
      {
        'title': '🛍️ Psst... Des bonnes affaires!',
        'body': 'Les vendeurs ont ajouté de super produits. Ne passez pas à côté!',
      },
      {
        'title': '⭐ On pense à vous!',
        'body': 'Votre marketplace préférée est toujours là pour vous. Des promos exceptionnelles vous attendent!',
      },
      {
        'title': '🔥 Ça bouge sur AlDi!',
        'body': 'Lives, ventes flash, nouveaux produits... Il se passe plein de choses! Revenez vite!',
      },
      {
        'title': '💝 Une pensée pour vous',
        'body': 'La communauté AlDi s\'agrandit! Venez découvrir les nouvelles boutiques et produits.',
      },
      {
        'title': '🚀 AlDi évolue!',
        'body': 'De nouvelles fonctionnalités et produits depuis votre dernière visite. Découvrez-les!',
      },
    ];
    
    // Retourner un message aléatoire
    final index = DateTime.now().millisecond % messages.length;
    return messages[index];
  }
  
  /// Créer une notification en base de données
  Future<void> _createNotificationInDB(
    String userId,
    String type,
    String title,
    String message,
  ) async {
    try {
      await _supabase.from('notifications').insert({
        'user_id': userId,
        'type': type,
        'title': title,
        'message': message,
        'is_read': false,
        'created_at': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Error creating notification in DB: $e');
    }
  }
  
  /// Arrêter les vérifications mais GARDER le token et l'abonnement realtime
  /// Appelé lors de la déconnexion - l'utilisateur continue de recevoir les notifications
  void stopActiveChecks() {
    _vendorReminderTimer?.cancel();
    _deliveryReminderTimer?.cancel();
    _clientReminderTimer?.cancel();
    _inactivityTimer?.cancel();
    debugPrint('🔔 Active timer checks stopped (realtime subscription kept)');
  }
  
  /// Arrêter TOUTES les vérifications et se désabonner
  /// Appelé uniquement si l'utilisateur veut vraiment arrêter les notifications
  Future<void> stopAllChecks() async {
    stopActiveChecks();
    _notificationChannel?.unsubscribe();
    _notificationChannel = null;
    
    // NE PAS supprimer les préférences - l'utilisateur continue de recevoir les notifs
    // même déconnecté via les triggers Supabase
    
    debugPrint('🔔 All notification checks stopped');
  }
  
  /// Désactiver complètement les notifications pour cet appareil
  Future<void> disableNotificationsCompletely() async {
    await stopAllChecks();
    
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString(_userIdKey);
    final token = prefs.getString(_deviceTokenKey);
    
    // Supprimer le token de la base
    if (userId != null && token != null) {
      try {
        await _supabase
            .from('user_push_tokens')
            .delete()
            .eq('user_id', userId)
            .eq('token', token);
      } catch (e) {
        debugPrint('Error removing push token: $e');
      }
    }
    
    // Nettoyer les préférences
    await prefs.remove(_userIdKey);
    await prefs.remove(_userTypeKey);
    await prefs.remove(_deviceTokenKey);
    
    debugPrint('🔔 Notifications completely disabled');
  }
  
  /// Marquer l'application comme ouverte (reset inactivité)
  Future<void> markAppOpened() async {
    await _updateLastOpenTime();
  }
  
  /// Dispose
  void dispose() {
    stopActiveChecks();
    _notificationChannel?.unsubscribe();
  }
}
