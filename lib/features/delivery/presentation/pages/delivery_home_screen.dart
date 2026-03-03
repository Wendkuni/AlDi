import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'dart:async';
import 'dart:convert';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/services/delivery_verification_service.dart';

/// Interface livreur style Bolt Food - Simple et épurée
/// Sans liste de commandes, focus sur la livraison en cours
class DeliveryHomeScreen extends StatefulWidget {
  const DeliveryHomeScreen({super.key});

  @override
  State<DeliveryHomeScreen> createState() => _DeliveryHomeScreenState();
}

class _DeliveryHomeScreenState extends State<DeliveryHomeScreen>
    with WidgetsBindingObserver {
  final _supabase = Supabase.instance.client;

  // État
  bool _isOnline = false;
  bool _isLoading = true;
  Map<String, dynamic>? _deliveryPerson;
  Map<String, dynamic>? _activeDelivery;
  Position? _currentPosition;
  List<Map<String, dynamic>> _availableDeliveries = [];
  bool _isAccepting = false;

  // Stats
  double _todayEarnings = 0;
  int _completedToday = 0;
  double _rating = 0;

  // Realtime
  RealtimeChannel? _deliverySubscription;
  Timer? _locationTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeDeliverer();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _deliverySubscription?.unsubscribe();
    _locationTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadActiveDelivery();
    }
  }

  Future<void> _initializeDeliverer() async {
    setState(() => _isLoading = true);

    try {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        if (mounted) context.go('/login');
        return;
      }

      // Charger profil livreur
      final profile = await _supabase
          .from('delivery_persons')
          .select()
          .eq('user_id', user.id)
          .maybeSingle();

      if (profile == null) {
        if (mounted) context.go('/delivery/setup');
        return;
      }

      if (profile['status'] != 'active') {
        if (mounted) context.go('/delivery/pending');
        return;
      }

      _deliveryPerson = profile;
      _isOnline = profile['is_available'] ?? false;
      _rating = (profile['rating'] ?? 0).toDouble();

      await _loadActiveDelivery();
      await _loadAvailableDeliveries();
      await _loadTodayStats();
      _setupRealtimeListener();
      _startLocationTracking();
    } catch (e) {
      debugPrint('Erreur init: $e');
    }

    setState(() => _isLoading = false);
  }

  Future<void> _loadActiveDelivery() async {
    if (_deliveryPerson == null) return;

    try {
      // D'abord charger l'assignment sans jointure complexe
      final assignment = await _supabase
          .from('delivery_assignments')
          .select('*')
          .eq('delivery_person_id', _deliveryPerson!['id'])
          .inFilter('status', ['assigned', 'picked_up'])
          .order('assigned_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (assignment != null) {
        // Enrichir avec les données de la commande
        final orderId = assignment['order_id'];
        if (orderId != null) {
          try {
            final order = await _supabase
                .from('orders')
                .select('*')
                .eq('id', orderId)
                .maybeSingle();

            if (order != null) {
              // Charger la boutique
              Map<String, dynamic>? shop;
              final shopId = order['shop_id'];
              if (shopId != null) {
                try {
                  shop = await _supabase
                      .from('shops')
                      .select('id, name, address, latitude, longitude, phone')
                      .eq('id', shopId)
                      .maybeSingle();
                } catch (_) {}
              }
              if (shop == null && order['vendor_id'] != null) {
                try {
                  shop = await _supabase
                      .from('shops')
                      .select('id, name, address, latitude, longitude, phone')
                      .eq('vendor_id', order['vendor_id'])
                      .maybeSingle();
                } catch (_) {}
              }

              assignment['orders'] = {
                ...order,
                'shops': shop,
              };
            }
          } catch (e) {
            debugPrint('Erreur chargement order pour active delivery: $e');
          }
        }
      }

      setState(() => _activeDelivery = assignment);
    } catch (e) {
      debugPrint('Erreur chargement livraison active: $e');
    }
  }

  /// Charger les livraisons AlDi disponibles (pending, non assignées)
  Future<void> _loadAvailableDeliveries() async {
    if (_deliveryPerson == null) return;

    try {
      // Étape 1: Charger les assignments pending sans jointure complexe
      final pendingAssignments = await _supabase
          .from('delivery_assignments')
          .select('*')
          .eq('status', 'pending')
          .isFilter('delivery_person_id', null)
          .order('created_at', ascending: false)
          .limit(50);

      debugPrint('📦 ${pendingAssignments.length} assignments pending trouvés');

      if (pendingAssignments.isEmpty) {
        if (mounted) setState(() => _availableDeliveries = []);
        return;
      }

      // Étape 2: Charger les détails des commandes associées
      final List<Map<String, dynamic>> enrichedDeliveries = [];

      for (final assignment in List<Map<String, dynamic>>.from(pendingAssignments)) {
        final orderId = assignment['order_id'];
        if (orderId == null) {
          debugPrint('  ⚠️ Assignment ${assignment['id']} sans order_id');
          continue;
        }

        try {
          final order = await _supabase
              .from('orders')
              .select('*')
              .eq('id', orderId)
              .maybeSingle();

          if (order == null) {
            debugPrint('  ⚠️ Commande $orderId introuvable');
            continue;
          }

          debugPrint('  📋 Order $orderId - delivery_mode: ${order['delivery_mode']}, status: ${order['status']}');

          // Accepter les commandes aldi_delivery, yiika_delivery, OU celles sans mode spécifié
          final deliveryMode = order['delivery_mode'];
          if (deliveryMode != null &&
              deliveryMode != 'aldi_delivery' &&
              deliveryMode != 'yiika_delivery') {
            debugPrint('  ⏭️ Mode $deliveryMode ignoré (pas AlDi)');
            continue;
          }

          // Charger la boutique si shop_id existe
          Map<String, dynamic>? shop;
          final shopId = order['shop_id'];
          if (shopId != null) {
            try {
              shop = await _supabase
                  .from('shops')
                  .select('id, name, address, latitude, longitude, phone')
                  .eq('id', shopId)
                  .maybeSingle();
            } catch (_) {}
          }
          if (shop == null && order['vendor_id'] != null) {
            try {
              shop = await _supabase
                  .from('shops')
                  .select('id, name, address, latitude, longitude, phone')
                  .eq('vendor_id', order['vendor_id'])
                  .maybeSingle();
            } catch (_) {}
          }

          // Assembler les données
          assignment['orders'] = {
            ...order,
            'shops': shop,
          };
          enrichedDeliveries.add(assignment);
        } catch (e) {
          debugPrint('  ❌ Erreur chargement order $orderId: $e');
        }
      }

      if (mounted) {
        setState(() => _availableDeliveries = enrichedDeliveries);
      }

      debugPrint('✅ ${_availableDeliveries.length} livraisons AlDi affichables');
    } catch (e) {
      debugPrint('❌ Erreur chargement livraisons disponibles: $e');
    }
  }

  /// Accepter une livraison
  Future<void> _acceptDelivery(Map<String, dynamic> delivery) async {
    if (_deliveryPerson == null || _isAccepting) return;

    setState(() => _isAccepting = true);

    try {
      bool success = false;
      String? errorMsg;

      // Essayer d'abord avec la fonction RPC
      try {
        final result = await _supabase.rpc(
          'accept_delivery',
          params: {'p_assignment_id': delivery['id']},
        );

        if (result is Map) {
          success = result['success'] == true;
          if (!success) errorMsg = result['error']?.toString();
        } else if (result == true) {
          success = true;
        }
      } catch (rpcError) {
        debugPrint('⚠️ RPC accept_delivery: $rpcError');

        // Fallback: accept_delivery_assignment
        try {
          final result2 = await _supabase.rpc(
            'accept_delivery_assignment',
            params: {'p_assignment_id': delivery['id']},
          );
          if (result2 is Map) {
            success = result2['success'] == true;
            if (!success) errorMsg = result2['error']?.toString();
          } else if (result2 == true) {
            success = true;
          }
        } catch (rpcError2) {
          debugPrint('⚠️ RPC accept_delivery_assignment: $rpcError2');

          // Dernier fallback: update direct
          try {
            await _supabase
                .from('delivery_assignments')
                .update({
                  'delivery_person_id': _deliveryPerson!['id'],
                  'status': 'assigned',
                  'assigned_at': DateTime.now().toIso8601String(),
                })
                .eq('id', delivery['id'])
                .eq('status', 'pending')
                .isFilter('delivery_person_id', null);

            success = true;
          } catch (updateError) {
            errorMsg = updateError.toString();
          }
        }
      }

      if (!success) {
        throw Exception(errorMsg ?? 'Erreur lors de l\'acceptation');
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Livraison acceptée ! Rendez-vous dans Historique > En cours'),
            backgroundColor: Colors.green,
          ),
        );
      }

      // Recharger les données
      await _loadActiveDelivery();
      await _loadAvailableDeliveries();
    } catch (e) {
      debugPrint('Erreur acceptation: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() => _isAccepting = false);
    }
  }

  Future<void> _loadTodayStats() async {
    if (_deliveryPerson == null) return;

    try {
      final today = DateTime.now();
      final startOfDay = DateTime(today.year, today.month, today.day);

      final deliveries = await _supabase
          .from('delivery_assignments')
          .select('delivery_fee')
          .eq('delivery_person_id', _deliveryPerson!['id'])
          .eq('status', 'delivered')
          .gte('delivered_at', startOfDay.toIso8601String());

      double earnings = 0;
      for (final d in deliveries) {
        earnings += (d['delivery_fee'] ?? 0) * 0.8;
      }

      setState(() {
        _todayEarnings = earnings;
        _completedToday = deliveries.length;
      });
    } catch (e) {
      debugPrint('Erreur stats: $e');
    }
  }

  void _setupRealtimeListener() {
    _deliverySubscription?.unsubscribe();
    _deliverySubscription = _supabase
        .channel('my_deliveries')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'delivery_assignments',
          callback: (payload) {
            _loadActiveDelivery();
            _loadAvailableDeliveries();
          },
        )
        .subscribe();
  }

  void _startLocationTracking() {
    _locationTimer?.cancel();
    _locationTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_isOnline && _activeDelivery != null) {
        _updateLocation();
      }
    });
    _updateLocation();
  }

  Future<void> _updateLocation() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }

      _currentPosition = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      // Position mise à jour localement (pas de colonnes de tracking en DB)
      // La position est disponible via _currentPosition pour la navigation
    } catch (e) {
      debugPrint('Erreur location: $e');
    }
  }

  Future<void> _toggleOnlineStatus() async {
    if (_deliveryPerson == null) return;

    try {
      final newStatus = !_isOnline;

      await _supabase
          .from('delivery_persons')
          .update({'is_available': newStatus})
          .eq('id', _deliveryPerson!['id']);

      setState(() => _isOnline = newStatus);

      // Charger les livraisons disponibles quand online
      if (newStatus) {
        _loadAvailableDeliveries();
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(newStatus
                ? '✅ Vous êtes maintenant en ligne'
                : '⏸️ Vous êtes hors ligne'),
            backgroundColor: newStatus ? Colors.green : Colors.grey,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      debugPrint('Erreur toggle: $e');
    }
  }

  Future<void> _confirmPickup() async {
    if (_activeDelivery == null) return;

    final orderId = _activeDelivery!['orders']?['id'] ??
        _activeDelivery!['order_id'];
    final assignmentId = _activeDelivery!['id'];

    // Ouvrir le scanner QR obligatoire
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: false,
      enableDrag: false,
      builder: (ctx) => _PickupQRScannerSheet(
        assignmentId: assignmentId,
        orderId: orderId,
        onSuccess: (result) {
          Navigator.pop(ctx);
          
          setState(() {
            _activeDelivery!['status'] = 'picked_up';
          });

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(result['message'] ?? '✅ Colis récupéré ! Direction le client 🚗'),
                backgroundColor: Colors.green,
                duration: const Duration(seconds: 3),
              ),
            );
          }
        },
      ),
    );
  }

  Future<void> _confirmDelivery() async {
    if (_activeDelivery == null) return;

    final orderId = _activeDelivery!['orders']?['id'] ??
        _activeDelivery!['order_id'];
    final orderNumber = orderId.toString().substring(0, 8).toUpperCase();
    final assignmentId = _activeDelivery!['id'];

    // Afficher QR code pour le client - PAS de bypass verbal
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: false,
      enableDrag: false,
      builder: (ctx) => _DeliveryConfirmationSheet(
        orderNumber: orderNumber,
        orderId: orderId,
        assignmentId: assignmentId,
        onConfirmed: () {
          setState(() => _activeDelivery = null);
          _loadTodayStats();
          _loadAvailableDeliveries();

          if (mounted) {
            Navigator.pop(ctx);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('🎉 Commande remise au client ! Bien joué'),
                backgroundColor: Colors.green,
                duration: Duration(seconds: 3),
              ),
            );
          }
        },
      ),
    );
  }

  void _openNavigation(double? lat, double? lng, String address) {
    if (lat != null && lng != null) {
      launchUrl(Uri.parse(
          'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'));
    } else {
      launchUrl(Uri.parse(
          'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(address)}'));
    }
  }

  void _callPhone(String? phone) {
    if (phone != null && phone.isNotEmpty) {
      launchUrl(Uri.parse('tel:$phone'));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: Colors.grey[100],
        body: const Center(
          child: CircularProgressIndicator(color: Colors.orange),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.grey[100],
      body: SafeArea(
        child: Column(
          children: [
            // Header avec toggle en ligne
            _buildHeader(),

            // Contenu principal: uniquement les livraisons disponibles AlDi
            Expanded(
              child: _buildWaitingView(),
            ),
          ],
        ),
      ),
    );
  }

  /// Bandeau indiquant qu'une livraison est en cours (redirige vers Historique)
  Widget _buildActiveDeliveryBanner() {
    final status = _activeDelivery!['status'] ?? 'assigned';
    final order = _activeDelivery!['orders'] as Map<String, dynamic>?;
    final shop = order?['shops'] as Map<String, dynamic>?;
    final shopName = shop?['name'] ?? 'Boutique';

    String statusLabel;
    IconData statusIcon;
    if (status == 'assigned') {
      statusLabel = 'À récupérer chez $shopName';
      statusIcon = Icons.store;
    } else if (status == 'picked_up') {
      statusLabel = 'En route vers le client';
      statusIcon = Icons.local_shipping;
    } else {
      statusLabel = 'Livraison en cours';
      statusIcon = Icons.delivery_dining;
    }

    return GestureDetector(
      onTap: () {
        // Ouvrir le détail de la livraison active en bottom sheet
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (ctx) => DraggableScrollableSheet(
            initialChildSize: 0.85,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            builder: (_, controller) => Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: SingleChildScrollView(
                controller: controller,
                child: _buildActiveDeliveryView(),
              ),
            ),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.orange[600]!, Colors.orange[400]!],
          ),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.orange.withOpacity(0.3),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(statusIcon, color: Colors.white, size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Livraison en cours',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    statusLabel,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.9),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Voir',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  SizedBox(width: 4),
                  Icon(Icons.arrow_forward_ios, color: Colors.white, size: 14),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          // Toggle En ligne / Hors ligne
          GestureDetector(
            onTap: _toggleOnlineStatus,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: BoxDecoration(
                color: _isOnline ? Colors.green : Colors.grey[300],
                borderRadius: BorderRadius.circular(50),
                boxShadow: _isOnline
                    ? [
                        BoxShadow(
                          color: Colors.green.withOpacity(0.3),
                          blurRadius: 15,
                          offset: const Offset(0, 5),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _isOnline ? Colors.white : Colors.grey[500],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    _isOnline ? 'En ligne' : 'Hors ligne',
                    style: TextStyle(
                      color: _isOnline ? Colors.white : Colors.grey[700],
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    _isOnline ? Icons.toggle_on : Icons.toggle_off,
                    color: _isOnline ? Colors.white : Colors.grey[500],
                    size: 28,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // Stats rapides
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildQuickStat(
                '${_todayEarnings.toStringAsFixed(0)} F',
                'Aujourd\'hui',
                Icons.account_balance_wallet,
                Colors.green,
              ),
              _buildQuickStat(
                '$_completedToday',
                'Livraisons',
                Icons.local_shipping,
                Colors.blue,
              ),
              _buildQuickStat(
                _rating > 0 ? _rating.toStringAsFixed(1) : '-',
                'Note',
                Icons.star,
                Colors.amber,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickStat(
      String value, String label, IconData icon, Color color) {
    return Column(
      children: [
        Icon(icon, color: color, size: 24),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: Colors.grey[600],
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _buildWaitingView() {
    // Si hors ligne, afficher l'écran hors ligne
    if (!_isOnline) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: Colors.grey.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.bedtime,
                  size: 80,
                  color: Colors.grey,
                ),
              ),
              const SizedBox(height: 32),
              const Text(
                'Vous êtes hors ligne',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'Passez en ligne pour recevoir des demandes',
                style: TextStyle(fontSize: 16, color: Colors.grey[600]),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              ElevatedButton.icon(
                onPressed: _toggleOnlineStatus,
                icon: const Icon(Icons.power_settings_new),
                label: const Text('Passer en ligne'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // En ligne: afficher les livraisons disponibles
    if (_availableDeliveries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.delivery_dining,
                  size: 80,
                  color: Colors.orange,
                ),
              ),
              const SizedBox(height: 32),
              const Text(
                'En attente de livraisons',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'Les nouvelles demandes apparaîtront automatiquement',
                style: TextStyle(fontSize: 16, color: Colors.grey[600]),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: () {
                  _loadAvailableDeliveries();
                  _loadActiveDelivery();
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Rafraîchir'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.orange,
                  side: const BorderSide(color: Colors.orange),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Liste des livraisons disponibles
    return RefreshIndicator(
      onRefresh: _loadAvailableDeliveries,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _availableDeliveries.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(
                children: [
                  Icon(Icons.local_shipping, color: Colors.orange[700]),
                  const SizedBox(width: 8),
                  Text(
                    '${_availableDeliveries.length} livraison${_availableDeliveries.length > 1 ? 's' : ''} disponible${_availableDeliveries.length > 1 ? 's' : ''}',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey[800],
                    ),
                  ),
                ],
              ),
            );
          }

          final delivery = _availableDeliveries[index - 1];
          return _buildAvailableDeliveryCard(delivery);
        },
      ),
    );
  }

  Widget _buildAvailableDeliveryCard(Map<String, dynamic> delivery) {
    final order = delivery['orders'] as Map<String, dynamic>?;
    final shop = order?['shops'] as Map<String, dynamic>?;

    final shopName = shop?['name'] ?? 'Boutique';
    final shopAddress = shop?['address'] ?? '';
    final deliveryAddress = order?['delivery_address'] ?? 'Adresse non spécifiée';
    final customerName = order?['customer_name'] ?? 'Client';
    final fee = delivery['delivery_fee'] ?? order?['delivery_fee'] ?? 500;
    final earnings = (fee * 0.8).toStringAsFixed(0);
    final totalAmount = order?['total_amount'] ?? 0;
    final distance = delivery['distance_km'];

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header avec commission
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.orange.withOpacity(0.1),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Row(
              children: [
                const Icon(Icons.store, color: Colors.orange, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    shopName,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.green,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$earnings F',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Itinéraire
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: const BoxDecoration(
                            color: Colors.orange,
                            shape: BoxShape.circle,
                          ),
                        ),
                        Container(
                          width: 2,
                          height: 30,
                          color: Colors.grey[300],
                        ),
                        Icon(Icons.location_on, color: Colors.green[700], size: 16),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            shopAddress.isNotEmpty ? shopAddress : shopName,
                            style: TextStyle(color: Colors.grey[700], fontSize: 13),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 20),
                          Text(
                            deliveryAddress is String ? deliveryAddress : 'Adresse client',
                            style: const TextStyle(
                              fontWeight: FontWeight.w500,
                              fontSize: 14,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),

                // Infos
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.person_outline, size: 16, color: Colors.grey[600]),
                        const SizedBox(width: 4),
                        Text(
                          customerName,
                          style: TextStyle(color: Colors.grey[600], fontSize: 13),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Icon(Icons.shopping_bag_outlined, size: 16, color: Colors.grey[600]),
                        const SizedBox(width: 4),
                        Text(
                          '$totalAmount F',
                          style: TextStyle(color: Colors.grey[600], fontSize: 13),
                        ),
                      ],
                    ),
                    if (distance != null)
                      Row(
                        children: [
                          Icon(Icons.straighten, size: 16, color: Colors.grey[600]),
                          const SizedBox(width: 4),
                          Text(
                            '${distance.toStringAsFixed(1)} km',
                            style: TextStyle(color: Colors.grey[600], fontSize: 13),
                          ),
                        ],
                      ),
                  ],
                ),

                const SizedBox(height: 16),

                // Bouton accepter
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: _isAccepting ? null : () => _acceptDelivery(delivery),
                    icon: _isAccepting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_circle),
                    label: Text(
                      _isAccepting ? 'Acceptation...' : 'Accepter la livraison',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.orange,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveDeliveryView() {
    final order = _activeDelivery!['orders'] as Map<String, dynamic>?;
    final status = _activeDelivery!['status'];
    final isPickedUp = status == 'picked_up';

    final shop = order?['shops'] as Map<String, dynamic>?;
    final shopName = shop?['name'] ?? 'Boutique';
    final shopAddress = shop?['address'] ?? 'Adresse non spécifiée';
    final shopPhone = shop?['phone'];
    final shopLat = shop?['latitude']?.toDouble();
    final shopLng = shop?['longitude']?.toDouble();

    final customerName = order?['customer_name'] ?? 'Client';
    final customerPhone = order?['customer_phone'];
    final deliveryAddress = order?['delivery_address'] ?? 'Adresse non spécifiée';
    final deliveryLat = order?['delivery_latitude']?.toDouble();
    final deliveryLng = order?['delivery_longitude']?.toDouble();

    final fee = _activeDelivery!['delivery_fee'] ?? order?['delivery_fee'] ?? 0;
    final earnings = (fee * 0.8).toStringAsFixed(0);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Étape actuelle
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isPickedUp
                    ? [Colors.green, Colors.green.shade700]
                    : [Colors.orange, Colors.orange.shade700],
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: (isPickedUp ? Colors.green : Colors.orange)
                      .withOpacity(0.3),
                  blurRadius: 15,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              children: [
                Icon(
                  isPickedUp ? Icons.directions_car : Icons.store,
                  color: Colors.white,
                  size: 48,
                ),
                const SizedBox(height: 12),
                Text(
                  isPickedUp ? 'En route vers le client' : 'Récupérer le colis',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Commission: $earnings F',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Destination actuelle
          _buildDestinationCard(
            isPickedUp: isPickedUp,
            title: isPickedUp ? customerName : shopName,
            subtitle: isPickedUp ? deliveryAddress : shopAddress,
            phone: isPickedUp ? customerPhone : shopPhone,
            lat: isPickedUp ? deliveryLat : shopLat,
            lng: isPickedUp ? deliveryLng : shopLng,
            icon: isPickedUp ? Icons.person : Icons.store,
            color: isPickedUp ? Colors.green : Colors.orange,
          ),

          const SizedBox(height: 16),

          // Informations de la commande
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.receipt, size: 20, color: Colors.grey[600]),
                    const SizedBox(width: 8),
                    Text(
                      'Commande #${order?['id']?.toString().substring(0, 8).toUpperCase() ?? ''}',
                      style: TextStyle(
                        color: Colors.grey[600],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${order?['total_amount'] ?? 0} F',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
                if (!isPickedUp) ...[
                  const SizedBox(height: 12),
                  const Divider(),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.person_outline,
                          size: 18, color: Colors.grey[500]),
                      const SizedBox(width: 8),
                      Text(
                        'Client: $customerName',
                        style: TextStyle(color: Colors.grey[600]),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.location_on_outlined,
                          size: 18, color: Colors.grey[500]),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          deliveryAddress,
                          style: TextStyle(color: Colors.grey[600]),
                          maxLines: 2,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Bouton d'action principal
          SizedBox(
            width: double.infinity,
            height: 60,
            child: ElevatedButton.icon(
              onPressed: isPickedUp ? _confirmDelivery : _confirmPickup,
              icon: Icon(
                isPickedUp ? Icons.check_circle : Icons.inventory_2,
                size: 28,
              ),
              label: Text(
                isPickedUp ? 'Confirmer la livraison' : 'J\'ai récupéré le colis',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: isPickedUp ? Colors.green : Colors.orange,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDestinationCard({
    required bool isPickedUp,
    required String title,
    required String subtitle,
    String? phone,
    double? lat,
    double? lng,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(color: Colors.grey[600]),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Boutons d'action
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openNavigation(lat, lng, subtitle),
                  icon: const Icon(Icons.navigation),
                  label: const Text('Naviguer'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: color,
                    side: BorderSide(color: color),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              if (phone != null && phone.isNotEmpty) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _callPhone(phone),
                    icon: const Icon(Icons.phone),
                    label: const Text('Appeler'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.blue,
                      side: const BorderSide(color: Colors.blue),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet de confirmation de livraison avec QR code
/// Le client DOIT scanner ce QR - pas de bypass verbal
class _DeliveryConfirmationSheet extends StatefulWidget {
  final String orderNumber;
  final String orderId;
  final String assignmentId;
  final VoidCallback onConfirmed;

  const _DeliveryConfirmationSheet({
    required this.orderNumber,
    required this.orderId,
    required this.assignmentId,
    required this.onConfirmed,
  });

  @override
  State<_DeliveryConfirmationSheet> createState() =>
      _DeliveryConfirmationSheetState();
}

class _DeliveryConfirmationSheetState
    extends State<_DeliveryConfirmationSheet> {
  final _supabase = Supabase.instance.client;
  RealtimeChannel? _statusChannel;
  bool _waitingForClient = true;

  @override
  void initState() {
    super.initState();
    // Écouter en temps réel quand le client scanne le QR
    _listenForClientConfirmation();
  }

  @override
  void dispose() {
    _statusChannel?.unsubscribe();
    super.dispose();
  }

  void _listenForClientConfirmation() {
    _statusChannel = _supabase
        .channel('delivery_confirm_${widget.assignmentId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'delivery_assignments',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: widget.assignmentId,
          ),
          callback: (payload) {
            final newStatus = payload.newRecord['status'];
            if (newStatus == 'delivered') {
              if (mounted) {
                setState(() => _waitingForClient = false);
                // Le client a scanné, livraison confirmée !
                widget.onConfirmed();
              }
            }
          },
        )
        .subscribe();

    // Aussi vérifier périodiquement (fallback si realtime échoue)
    _checkDeliveryStatus();
  }

  Future<void> _checkDeliveryStatus() async {
    await Future.delayed(const Duration(seconds: 5));
    if (!mounted || !_waitingForClient) return;

    try {
      final assignment = await _supabase
          .from('delivery_assignments')
          .select('status')
          .eq('id', widget.assignmentId)
          .maybeSingle();

      if (assignment != null && assignment['status'] == 'delivered') {
        if (mounted) {
          setState(() => _waitingForClient = false);
          widget.onConfirmed();
          return;
        }
      }
    } catch (e) {
      debugPrint('Erreur check status: $e');
    }

    // Continuer à vérifier
    if (mounted && _waitingForClient) {
      _checkDeliveryStatus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final qrData = DeliveryVerificationService.generateSimpleQRData(widget.orderId);

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Poignée
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          const SizedBox(height: 24),

          const Icon(
            Icons.qr_code_2,
            size: 48,
            color: Colors.green,
          ),

          const SizedBox(height: 16),

          const Text(
            'Confirmation de livraison',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            'Le client DOIT scanner ce code pour confirmer la réception',
            style: TextStyle(color: Colors.grey[600]),
            textAlign: TextAlign.center,
          ),

          const SizedBox(height: 24),

          // QR Code
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.green, width: 3),
              borderRadius: BorderRadius.circular(16),
            ),
            child: QrImageView(
              data: qrData['qrData'] as String,
              version: QrVersions.auto,
              size: 180,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: Colors.green,
              ),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: Colors.black,
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Code de commande
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.blue[50],
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Text(
                  'Code: #${widget.orderNumber}',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue[800],
                    letterSpacing: 2,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Indicateur d'attente
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.orange[50],
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange[200]!),
            ),
            child: Row(
              children: [
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.orange,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'En attente du scan client...',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.orange,
                        ),
                      ),
                      Text(
                        'Montrez ce QR code au client pour qu\'il le scanne',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Bouton fermer (annuler sans confirmer)
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                'Fermer (la livraison reste en cours)',
                style: TextStyle(color: Colors.grey[600]),
              ),
            ),
          ),

          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// Bottom sheet pour scanner le QR code du vendeur au pickup
class _PickupQRScannerSheet extends StatefulWidget {
  final String assignmentId;
  final String orderId;
  final Function(Map<String, dynamic>) onSuccess;

  const _PickupQRScannerSheet({
    required this.assignmentId,
    required this.orderId,
    required this.onSuccess,
  });

  @override
  State<_PickupQRScannerSheet> createState() => _PickupQRScannerSheetState();
}

class _PickupQRScannerSheetState extends State<_PickupQRScannerSheet> {
  final MobileScannerController _scannerController = MobileScannerController();
  final TextEditingController _manualCodeController = TextEditingController();
  bool _isProcessing = false;
  bool _hasScanned = false;
  bool _showManualInput = false;

  @override
  void dispose() {
    _scannerController.dispose();
    _manualCodeController.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_isProcessing || _hasScanned) return;

    final List<Barcode> barcodes = capture.barcodes;
    if (barcodes.isEmpty) return;

    final String? code = barcodes.first.rawValue;
    if (code == null || code.isEmpty) return;

    setState(() {
      _isProcessing = true;
      _hasScanned = true;
    });

    try {
      // Parser le QR code pour obtenir le numéro de commande
      final orderNumber = DeliveryVerificationService.parseQRCode(code);

      if (orderNumber == null) {
        setState(() {
          _isProcessing = false;
          _hasScanned = false;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('❌ QR code non reconnu. Essayez le mode manuel.'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      await _verifyOrderNumber(orderNumber);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _hasScanned = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _verifyManualCode() async {
    final code = _manualCodeController.text.trim();
    if (code.isEmpty) return;

    setState(() => _isProcessing = true);
    await _verifyOrderNumber(code);
  }

  Future<void> _verifyOrderNumber(String orderNumber) async {
    try {
      final result = await DeliveryVerificationService.verifyByOrderNumber(
        orderNumber: orderNumber,
        verifierId: Supabase.instance.client.auth.currentUser!.id,
        assignmentId: widget.assignmentId,
        role: 'deliverer',
      );

      if (!mounted) return;

      if (result['success'] == true) {
        widget.onSuccess(result);
      } else {
        setState(() {
          _isProcessing = false;
          _hasScanned = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['error'] ?? 'Erreur de vérification'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _hasScanned = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.8,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Handle
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.qr_code_scanner,
                    color: Colors.orange,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Scanner le QR du vendeur',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Scannez le QR affiché par le vendeur pour confirmer',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),

          // Scanner ou saisie manuelle
          Expanded(
            child: _showManualInput
                ? _buildManualInput()
                : _buildScanner(),
          ),

          // Actions
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                if (!_showManualInput) ...[
                  // Flashlight toggle
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        onPressed: () => _scannerController.toggleTorch(),
                        icon: const Icon(Icons.flashlight_on),
                        tooltip: 'Lampe torche',
                      ),
                      const SizedBox(width: 32),
                      IconButton(
                        onPressed: () => _scannerController.switchCamera(),
                        icon: const Icon(Icons.cameraswitch),
                        tooltip: 'Changer caméra',
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],

                // Toggle mode
                TextButton.icon(
                  onPressed: () {
                    setState(() => _showManualInput = !_showManualInput);
                  },
                  icon: Icon(_showManualInput
                      ? Icons.qr_code_scanner
                      : Icons.keyboard),
                  label: Text(_showManualInput
                      ? 'Scanner le QR code'
                      : 'Entrer le code manuellement'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScanner() {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: MobileScanner(
            controller: _scannerController,
            onDetect: _onDetect,
          ),
        ),

        // Overlay cadre de scan
        Center(
          child: Container(
            width: 250,
            height: 250,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.orange, width: 3),
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),

        // Loading overlay
        if (_isProcessing)
          Container(
            color: Colors.black54,
            child: const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: Colors.white),
                  SizedBox(height: 16),
                  Text(
                    'Vérification en cours...',
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildManualInput() {
    final expectedNumber = widget.orderId.length >= 8
        ? widget.orderId.substring(0, 8).toUpperCase()
        : widget.orderId.toUpperCase();

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.tag, size: 64, color: Colors.orange[300]),
          const SizedBox(height: 24),
          const Text(
            'Saisir le numéro de commande',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Demandez le numéro au vendeur si le scan ne fonctionne pas',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey[600]),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _manualCodeController,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              letterSpacing: 3,
            ),
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              hintText: 'Ex: $expectedNumber',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Colors.orange),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Colors.orange, width: 2),
              ),
              prefixText: '#',
              prefixStyle: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isProcessing ? null : _verifyManualCode,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _isProcessing
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Vérifier',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
