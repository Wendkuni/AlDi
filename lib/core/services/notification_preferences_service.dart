import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Service de gestion des préférences de notifications
class NotificationPreferencesService {
  static final NotificationPreferencesService _instance = NotificationPreferencesService._internal();
  factory NotificationPreferencesService() => _instance;
  NotificationPreferencesService._internal();

  final _supabase = Supabase.instance.client;
  
  // Clés des préférences
  static const String _newProductKey = 'notif_new_product';
  static const String _orderUpdateKey = 'notif_order_update';
  static const String _deliveryArrivedKey = 'notif_delivery_arrived';
  static const String _clientArrivedKey = 'notif_client_arrived';
  static const String _liveStreamKey = 'notif_live_stream';
  static const String _flashSaleKey = 'notif_flash_sale';
  
  // Valeurs par défaut
  bool _newProduct = true;
  bool _orderUpdate = true;
  bool _deliveryArrived = true;
  bool _clientArrived = true;
  bool _liveStream = true;
  bool _flashSale = true;
  
  // Getters
  bool get newProduct => _newProduct;
  bool get orderUpdate => _orderUpdate;
  bool get deliveryArrived => _deliveryArrived;
  bool get clientArrived => _clientArrived;
  bool get liveStream => _liveStream;
  bool get flashSale => _flashSale;
  
  /// Charger les préférences
  Future<void> loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      _newProduct = prefs.getBool(_newProductKey) ?? true;
      _orderUpdate = prefs.getBool(_orderUpdateKey) ?? true;
      _deliveryArrived = prefs.getBool(_deliveryArrivedKey) ?? true;
      _clientArrived = prefs.getBool(_clientArrivedKey) ?? true;
      _liveStream = prefs.getBool(_liveStreamKey) ?? true;
      _flashSale = prefs.getBool(_flashSaleKey) ?? true;
      
      debugPrint('🔔 Notification preferences loaded');
    } catch (e) {
      debugPrint('Error loading notification preferences: $e');
    }
  }
  
  /// Sauvegarder une préférence
  Future<void> setNewProduct(bool value) async {
    _newProduct = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_newProductKey, value);
  }
  
  Future<void> setOrderUpdate(bool value) async {
    _orderUpdate = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_orderUpdateKey, value);
  }
  
  Future<void> setDeliveryArrived(bool value) async {
    _deliveryArrived = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_deliveryArrivedKey, value);
  }
  
  Future<void> setClientArrived(bool value) async {
    _clientArrived = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_clientArrivedKey, value);
  }
  
  Future<void> setLiveStream(bool value) async {
    _liveStream = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_liveStreamKey, value);
  }
  
  Future<void> setFlashSale(bool value) async {
    _flashSale = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_flashSaleKey, value);
  }
  
  /// Envoyer une notification (utilisé par le système)
  Future<void> sendNotification({
    required String userId,
    required String type,
    required String title,
    required String message,
    Map<String, dynamic>? data,
  }) async {
    // Vérifier si l'utilisateur a activé ce type de notification
    bool shouldSend = true;
    
    switch (type) {
      case 'new_product':
        shouldSend = _newProduct;
        break;
      case 'order_update':
        shouldSend = _orderUpdate;
        break;
      case 'delivery_arrived':
        shouldSend = _deliveryArrived;
        break;
      case 'client_arrived':
        shouldSend = _clientArrived;
        break;
      case 'live_stream':
        shouldSend = _liveStream;
        break;
      case 'flash_sale':
        shouldSend = _flashSale;
        break;
    }
    
    if (!shouldSend) {
      debugPrint('🔕 Notification blocked by user preference: $type');
      return;
    }
    
    try {
      await _supabase.from('notifications').insert({
        'user_id': userId,
        'type': type,
        'title': title,
        'message': message,
        'data': data,
        'is_read': false,
        'created_at': DateTime.now().toIso8601String(),
      });
      
      debugPrint('🔔 Notification sent: $type');
    } catch (e) {
      debugPrint('Error sending notification: $e');
    }
  }
}
