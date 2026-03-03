import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'connectivity_service.dart';

/// Types d'actions à synchroniser
enum SyncActionType {
  addToCart,
  removeFromCart,
  updateCartQuantity,
  addFavorite,
  removeFavorite,
  submitReview,
}

/// Action en attente de synchronisation
class PendingAction {
  final String id;
  final SyncActionType type;
  final Map<String, dynamic> data;
  final DateTime createdAt;
  int retryCount;
  
  PendingAction({
    required this.id,
    required this.type,
    required this.data,
    required this.createdAt,
    this.retryCount = 0,
  });
  
  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'data': data,
    'createdAt': createdAt.toIso8601String(),
    'retryCount': retryCount,
  };
  
  factory PendingAction.fromJson(Map<String, dynamic> json) => PendingAction(
    id: json['id'],
    type: SyncActionType.values.firstWhere((e) => e.name == json['type']),
    data: json['data'],
    createdAt: DateTime.parse(json['createdAt']),
    retryCount: json['retryCount'] ?? 0,
  );
}

/// Service de synchronisation pour mode hors-ligne
class SyncService {
  static final SyncService _instance = SyncService._();
  factory SyncService() => _instance;
  SyncService._();
  
  static const String _pendingActionsKey = 'pending_sync_actions';
  static const int _maxRetries = 3;
  
  final _supabase = Supabase.instance.client;
  SharedPreferences? _prefs;
  Timer? _syncTimer;
  bool _isSyncing = false;
  
  final _syncStatusController = StreamController<SyncStatus>.broadcast();
  Stream<SyncStatus> get syncStatusStream => _syncStatusController.stream;
  
  int get pendingCount => _pendingActions.length;
  
  List<PendingAction> _pendingActions = [];
  
  /// Initialiser le service
  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    await _loadPendingActions();
    _startSyncTimer();
    
    // Écouter les changements de connectivité
    ConnectivityService().qualityStream.listen((quality) {
      if (quality != ConnectionQuality.none && _pendingActions.isNotEmpty) {
        syncNow();
      }
    });
    
    debugPrint('✅ SyncService initialisé - ${_pendingActions.length} actions en attente');
  }
  
  /// Charger les actions en attente depuis le stockage
  Future<void> _loadPendingActions() async {
    try {
      final data = _prefs?.getString(_pendingActionsKey);
      if (data != null) {
        final list = jsonDecode(data) as List;
        _pendingActions = list.map((e) => PendingAction.fromJson(e)).toList();
      }
    } catch (e) {
      debugPrint('Erreur chargement actions: $e');
      _pendingActions = [];
    }
  }
  
  /// Sauvegarder les actions en attente
  Future<void> _savePendingActions() async {
    try {
      final data = jsonEncode(_pendingActions.map((e) => e.toJson()).toList());
      await _prefs?.setString(_pendingActionsKey, data);
    } catch (e) {
      debugPrint('Erreur sauvegarde actions: $e');
    }
  }
  
  /// Démarrer le timer de synchronisation
  void _startSyncTimer() {
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(const Duration(minutes: 2), (_) {
      if (ConnectivityService().isConnected && _pendingActions.isNotEmpty) {
        syncNow();
      }
    });
  }
  
  /// Ajouter une action à synchroniser
  Future<void> addAction(SyncActionType type, Map<String, dynamic> data) async {
    final action = PendingAction(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      type: type,
      data: data,
      createdAt: DateTime.now(),
    );
    
    _pendingActions.add(action);
    await _savePendingActions();
    
    _syncStatusController.add(SyncStatus(
      pending: _pendingActions.length,
      isSyncing: false,
    ));
    
    // Si connecté, essayer de sync immédiatement
    if (ConnectivityService().isConnected) {
      syncNow();
    }
  }
  
  /// Synchroniser maintenant
  Future<void> syncNow() async {
    if (_isSyncing || _pendingActions.isEmpty) return;
    if (!ConnectivityService().isConnected) return;
    
    _isSyncing = true;
    _syncStatusController.add(SyncStatus(
      pending: _pendingActions.length,
      isSyncing: true,
    ));
    
    final actionsToSync = List<PendingAction>.from(_pendingActions);
    
    for (final action in actionsToSync) {
      try {
        await _executeAction(action);
        _pendingActions.remove(action);
      } catch (e) {
        debugPrint('Erreur sync action ${action.type}: $e');
        action.retryCount++;
        
        if (action.retryCount >= _maxRetries) {
          _pendingActions.remove(action);
          debugPrint('Action abandonnée après $_maxRetries tentatives');
        }
      }
    }
    
    await _savePendingActions();
    _isSyncing = false;
    
    _syncStatusController.add(SyncStatus(
      pending: _pendingActions.length,
      isSyncing: false,
    ));
  }
  
  /// Exécuter une action
  Future<void> _executeAction(PendingAction action) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;
    
    switch (action.type) {
      case SyncActionType.addToCart:
        await _supabase.from('cart_items').upsert({
          'user_id': userId,
          'product_id': action.data['product_id'],
          'quantity': action.data['quantity'],
          'selected_color': action.data['selected_color'],
          'selected_size': action.data['selected_size'],
          'selected_shoes_size': action.data['selected_shoes_size'],
        });
        break;
        
      case SyncActionType.removeFromCart:
        await _supabase.from('cart_items')
            .delete()
            .eq('user_id', userId)
            .eq('product_id', action.data['product_id']);
        break;
        
      case SyncActionType.updateCartQuantity:
        await _supabase.from('cart_items')
            .update({'quantity': action.data['quantity']})
            .eq('user_id', userId)
            .eq('product_id', action.data['product_id']);
        break;
        
      case SyncActionType.addFavorite:
        await _supabase.from('favorites').upsert({
          'user_id': userId,
          'product_id': action.data['product_id'],
        });
        break;
        
      case SyncActionType.removeFavorite:
        await _supabase.from('favorites')
            .delete()
            .eq('user_id', userId)
            .eq('product_id', action.data['product_id']);
        break;
        
      case SyncActionType.submitReview:
        await _supabase.from('reviews').insert({
          'user_id': userId,
          'product_id': action.data['product_id'],
          'rating': action.data['rating'],
          'comment': action.data['comment'],
        });
        break;
    }
  }
  
  /// Vider les actions en attente
  Future<void> clearPendingActions() async {
    _pendingActions.clear();
    await _savePendingActions();
    _syncStatusController.add(SyncStatus(pending: 0, isSyncing: false));
  }
  
  /// Libérer les ressources
  void dispose() {
    _syncTimer?.cancel();
    _syncStatusController.close();
  }
}

/// Statut de synchronisation
class SyncStatus {
  final int pending;
  final bool isSyncing;
  
  SyncStatus({required this.pending, required this.isSyncing});
}
