import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../../core/widgets/order_tracking_widget.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/services/navigation_service.dart';
import '../../../../core/services/chat_service.dart';
import '../../../../core/services/delivery_verification_service.dart';
import '../../../../core/utils/error_handler.dart';
import '../../../shared/presentation/pages/chat_screen.dart';
import '../../../shared/presentation/pages/rate_delivery_screen.dart';

class OrderDetailScreen extends StatefulWidget {
  final String orderId;

  const OrderDetailScreen({super.key, required this.orderId});

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  final _supabase = Supabase.instance.client;
  final _chatService = ChatService();

  bool _isLoading = true;
  bool _isProcessing = false;
  bool _isVendor = false; // True si c'est le vendeur qui visualise
  Map<String, dynamic>? _order;
  List<Map<String, dynamic>> _orderItems = [];
  List<Map<String, dynamic>> _orderShops = []; // Boutiques liées à la commande
  Map<String, dynamic>? _deliveryAssignment; // Assignment du livreur AlDi

  @override
  void initState() {
    super.initState();
    _loadOrderDetails();
    _setupRealtimeSubscription();
  }

  void _setupRealtimeSubscription() {
    _supabase
        .channel('order_${widget.orderId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'orders',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: widget.orderId,
          ),
          callback: (payload) {
            if (mounted) {
              _loadOrderDetails();
            }
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    _supabase.channel('order_${widget.orderId}').unsubscribe();
    super.dispose();
  }

  Future<void> _loadOrderDetails() async {
    try {
      // Charger la commande
      final orderResponse = await _supabase
          .from('orders')
          .select()
          .eq('id', widget.orderId)
          .single();

      // Charger les items avec les produits ET leur shop_id
      final itemsResponse = await _supabase
          .from('order_items')
          .select(
            '*, product:products(id, name, price, image_urls, vendor_id, shop_id)',
          )
          .eq('order_id', widget.orderId);

      final items = List<Map<String, dynamic>>.from(itemsResponse);

      // Collecter les shop_ids et vendor_ids uniques pour charger les boutiques
      final shopIds = <String>{};
      final vendorIds = <String>{};

      for (final item in items) {
        final shopId = item['product']?['shop_id'];
        final vendorId = item['product']?['vendor_id'];
        if (shopId != null) {
          shopIds.add(shopId as String);
        }
        if (vendorId != null) {
          vendorIds.add(vendorId as String);
        }
      }

      // Charger les boutiques par shop_id d'abord
      List<Map<String, dynamic>> shops = [];
      if (shopIds.isNotEmpty) {
        final shopsResponse = await _supabase
            .from('shops')
            .select('id, name, address, latitude, longitude')
            .inFilter('id', shopIds.toList());
        shops = List<Map<String, dynamic>>.from(shopsResponse);
      }

      // Si pas de boutiques trouvées par shop_id, essayer par vendor_id
      if (shops.isEmpty && vendorIds.isNotEmpty) {
        final shopsResponse = await _supabase
            .from('shops')
            .select('id, name, address, latitude, longitude')
            .inFilter('vendor_id', vendorIds.toList());
        shops = List<Map<String, dynamic>>.from(shopsResponse);
        debugPrint('🏪 Boutiques trouvées par vendor_id: ${shops.length}');
      }

      // Charger l'assignment du livreur AlDi si c'est une livraison AlDi
      Map<String, dynamic>? deliveryAssignment;
      if (orderResponse['delivery_mode'] == 'aldi_delivery') {
        try {
          final assignmentResponse = await _supabase
              .from('delivery_assignments')
              .select('''
                id, status, delivery_person_id,
                delivery_persons (id, user_id, full_name, phone, vehicle_type)
              ''')
              .eq('order_id', widget.orderId)
              .maybeSingle();

          deliveryAssignment = assignmentResponse;
          if (deliveryAssignment != null) {
            debugPrint(
              '🚚 Livreur trouvé: ${deliveryAssignment['delivery_persons']?['full_name']}',
            );
          }
        } catch (e) {
          debugPrint('⚠️ Erreur chargement livreur: $e');
        }
      }

      // Détecter si c'est le vendeur qui visualise la commande
      final currentUserId = _supabase.auth.currentUser?.id;
      final vendorId = orderResponse['vendor_id'];
      final isVendor = currentUserId != null && currentUserId == vendorId;

      setState(() {
        _order = orderResponse;
        _orderItems = items;
        _orderShops = shops;
        _deliveryAssignment = deliveryAssignment;
        _isVendor = isVendor;
        _isLoading = false;
      });

      debugPrint(
        '📦 Commande chargée: ${_orderItems.length} items, ${_orderShops.length} boutiques, isVendor: $_isVendor',
      );
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
      setState(() => _isLoading = false);
    }
  }

  Future<void> _confirmDelivery() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.verified, color: Colors.green),
            const SizedBox(width: 8),
            const Text('Confirmer la réception'),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'En confirmant, vous attestez avoir bien reçu votre commande en bon état.',
            ),
            SizedBox(height: 12),
            Text(
              '💰 Le paiement sera libéré au vendeur.',
              style: TextStyle(fontWeight: FontWeight.w500),
            ),
            SizedBox(height: 8),
            Text(
              '⚠️ Cette action est irréversible.',
              style: TextStyle(color: Colors.orange, fontSize: 13),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            icon: const Icon(Icons.check),
            label: const Text('Confirmer'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isProcessing = true);

    try {
      // Appeler la fonction de libération de l'escrow
      await _supabase.rpc(
        'release_escrow_payment',
        params: {'p_order_id': widget.orderId},
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Réception confirmée ! Merci pour votre achat.'),
            backgroundColor: Colors.green,
          ),
        );
        _loadOrderDetails();

        // Afficher l'écran de notation si c'est une livraison AlDi
        _showDeliveryRatingScreen();
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    } finally {
      setState(() => _isProcessing = false);
    }
  }

  /// Affiche l'écran de notation du livreur après confirmation
  Future<void> _showDeliveryRatingScreen() async {
    // Vérifier si c'est une livraison AlDi avec un livreur assigné
    if (_deliveryAssignment == null) return;

    final deliveryPerson = _deliveryAssignment!['delivery_persons'] as Map<String, dynamic>?;
    if (deliveryPerson == null) return;

    final deliveryPersonId = deliveryPerson['id'] as String?;
    if (deliveryPersonId == null) return;

    // Petit délai pour laisser le temps au SnackBar de s'afficher
    await Future.delayed(const Duration(milliseconds: 500));

    if (!mounted) return;

    // Ouvrir l'écran de notation style Bolt Food
    await Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (context) => RateDeliveryScreen(
          orderId: widget.orderId,
          deliveryPersonId: deliveryPersonId,
          deliveryPersonName: deliveryPerson['full_name'] as String?,
          deliveryPersonPhoto: null, // À ajouter si disponible
        ),
      ),
    );
  }

  Future<void> _cancelOrder() async {
    final reason = await showDialog<String>(
      context: context,
      builder: (context) {
        String selectedReason = 'Changement d\'avis';

        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: Row(
                children: [
                  Icon(Icons.cancel, color: Colors.red),
                  const SizedBox(width: 8),
                  const Text('Annuler la commande'),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Pourquoi souhaitez-vous annuler ?'),
                  const SizedBox(height: 12),
                  _buildReasonOption(
                    'Changement d\'avis',
                    selectedReason,
                    (v) => setDialogState(() => selectedReason = v!),
                  ),
                  _buildReasonOption(
                    'Délai trop long',
                    selectedReason,
                    (v) => setDialogState(() => selectedReason = v!),
                  ),
                  _buildReasonOption(
                    'Trouvé moins cher ailleurs',
                    selectedReason,
                    (v) => setDialogState(() => selectedReason = v!),
                  ),
                  _buildReasonOption(
                    'Erreur de commande',
                    selectedReason,
                    (v) => setDialogState(() => selectedReason = v!),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.info_outline, size: 16, color: Colors.blue),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Votre paiement sera remboursé',
                            style: TextStyle(fontSize: 12, color: Colors.blue),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Retour'),
                ),
                ElevatedButton.icon(
                  onPressed: () => Navigator.pop(context, selectedReason),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                  icon: const Icon(Icons.cancel, size: 18),
                  label: const Text('Annuler'),
                ),
              ],
            );
          },
        );
      },
    );

    if (reason == null) return;

    setState(() => _isProcessing = true);

    try {
      await _supabase.rpc(
        'refund_escrow_payment',
        params: {'p_order_id': widget.orderId, 'p_reason': reason},
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Commande annulée. Remboursement en cours.'),
            backgroundColor: Colors.orange,
          ),
        );
        _loadOrderDetails();
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    } finally {
      setState(() => _isProcessing = false);
    }
  }

  Widget _buildReasonOption(
    String value,
    String groupValue,
    ValueChanged<String?> onChanged,
  ) {
    return RadioListTile<String>(
      value: value,
      groupValue: groupValue,
      onChanged: onChanged,
      title: Text(value, style: const TextStyle(fontSize: 14)),
      dense: true,
      contentPadding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
    );
  }

  Future<void> _contactVendor() async {
    final currentUser = _supabase.auth.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez vous connecter pour contacter le vendeur'),
        ),
      );
      return;
    }

    if (_orderItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible de contacter le vendeur')),
      );
      return;
    }

    final vendorId = _orderItems.first['product']?['vendor_id'];
    debugPrint('📞 vendor_id trouvé: $vendorId');

    if (vendorId == null || vendorId.toString().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vendeur non trouvé'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (currentUser.id == vendorId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vous ne pouvez pas vous contacter vous-même'),
        ),
      );
      return;
    }

    try {
      // Récupérer le nom du vendeur
      String vendorName = 'Vendeur';
      if (_orderShops.isNotEmpty) {
        vendorName = _orderShops.first['name'] ?? 'Vendeur';
      }

      // Créer ou récupérer la conversation
      final conversationId = await _chatService.getOrCreateConversation(
        userId1: currentUser.id,
        userId2: vendorId,
      );

      if (conversationId != null && mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ChatScreen(
              conversationId: conversationId,
              otherUserName: vendorName,
              otherUserId: vendorId,
            ),
          ),
        );
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Impossible d\'ouvrir la conversation'),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    }
  }

  /// Bouton pour contacter le livreur AlDi
  Widget _buildContactDelivererButton() {
    final delivererInfo =
        _deliveryAssignment!['delivery_persons'] as Map<String, dynamic>?;
    final delivererName = delivererInfo?['full_name'] ?? 'Livreur';
    final vehicleType = delivererInfo?['vehicle_type'] ?? 'moto';

    String vehicleEmoji;
    switch (vehicleType) {
      case 'car':
        vehicleEmoji = '🚗';
        break;
      case 'bike':
        vehicleEmoji = '🚴';
        break;
      default:
        vehicleEmoji = '🛵';
    }

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: _contactDeliverer,
        icon: const Icon(Icons.chat, size: 20),
        label: Text('💬 Contacter $delivererName $vehicleEmoji'),
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.blue[700],
          side: BorderSide(color: Colors.blue[300]!),
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    );
  }

  /// Ouvre une conversation avec le livreur assigné à cette commande
  Future<void> _contactDeliverer() async {
    final currentUser = _supabase.auth.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vous devez être connecté pour contacter le livreur'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // Récupérer l'ID utilisateur du livreur (pas l'ID de delivery_person)
    final delivererInfo =
        _deliveryAssignment?['delivery_persons'] as Map<String, dynamic>?;
    final delivererUserId = delivererInfo?['user_id'] as String?;
    final delivererName = delivererInfo?['full_name'] ?? 'Livreur';

    if (delivererUserId == null || delivererUserId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Livreur non trouvé'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    // Vérifier qu'on ne se contacte pas soi-même
    if (currentUser.id == delivererUserId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vous ne pouvez pas vous contacter vous-même'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    try {
      // Créer ou récupérer la conversation
      final conversationId = await _chatService.getOrCreateConversation(
        userId1: currentUser.id,
        userId2: delivererUserId,
      );

      if (conversationId != null && mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ChatScreen(
              conversationId: conversationId,
              otherUserName: delivererName,
              otherUserId: delivererUserId,
            ),
          ),
        );

        debugPrint(
          '💬 Conversation ouverte avec livreur $delivererName (ID: $delivererUserId)',
        );
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Impossible d\'ouvrir la conversation'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('❌ Erreur contact livreur: $e');
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    }
  }

  Future<void> _navigateToVendor() async {
    // Utiliser les boutiques déjà chargées
    if (_orderShops.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Boutique non trouvée')));
      return;
    }

    try {
      // Si une seule boutique, naviguer directement
      if (_orderShops.length == 1) {
        await _navigateToShop(_orderShops.first);
      } else {
        // Plusieurs boutiques: afficher un dialogue de choix
        await _showShopSelectionDialog(_orderShops);
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    }
  }

  Future<void> _navigateToShop(Map<String, dynamic> shop) async {
    // Conversion robuste des coordonnées (peuvent être double ou String)
    double? lat;
    double? lng;

    if (shop['latitude'] != null) {
      lat = shop['latitude'] is double
          ? shop['latitude'] as double
          : double.tryParse(shop['latitude'].toString());
    }
    if (shop['longitude'] != null) {
      lng = shop['longitude'] is double
          ? shop['longitude'] as double
          : double.tryParse(shop['longitude'].toString());
    }

    final shopName = shop['name'] as String? ?? 'Boutique';
    final address = shop['address'] as String?;

    debugPrint(
      '🗺️ Navigation vers boutique: $shopName, lat: $lat, lng: $lng, address: $address',
    );

    // Vérifier si c'est une commande pickup (pour afficher le bouton "Arrivé")
    final isPickup = _order?['delivery_mode'] == 'pickup';

    if (lat != null && lng != null && lat != 0 && lng != 0) {
      // Ouvrir la navigation intégrée dans l'application
      context.push(
        '/navigation',
        extra: {
          'lat': lat,
          'lng': lng,
          'name': shopName,
          'address': address,
          // Passer l'orderId et shopName pour les commandes pickup
          if (isPickup) 'orderId': widget.orderId,
          if (isPickup) 'shopName': shopName,
        },
      );
    } else if (address != null && address.isNotEmpty) {
      // Si pas de coordonnées, essayer de naviguer par adresse avec Google Maps externe
      final success = await NavigationService.navigateToAddress(
        address,
        context: context,
      );
      if (!success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible d\'ouvrir la navigation')),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Adresse de la boutique non disponible. Demandez au vendeur de mettre à jour sa localisation.',
          ),
          backgroundColor: Colors.orange,
        ),
      );
    }
  }

  Future<void> _showShopSelectionDialog(
    List<Map<String, dynamic>> shops,
  ) async {
    await showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Choisir une boutique',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Votre commande contient des produits de plusieurs boutiques',
              style: TextStyle(color: Colors.grey, fontSize: 13),
            ),
            const SizedBox(height: 16),
            ...shops.map(
              (shop) => ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppTheme.primaryColor.withOpacity(0.1),
                  child: Icon(Icons.store, color: AppTheme.primaryColor),
                ),
                title: Text(shop['name'] ?? 'Boutique'),
                subtitle: Text(
                  shop['address'] ?? 'Adresse non disponible',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.navigation, color: Colors.green),
                onTap: () {
                  Navigator.pop(context);
                  _navigateToShop(shop);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Détails commande')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_order == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Détails commande')),
        body: const Center(child: Text('Commande non trouvée')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Commande #${widget.orderId.substring(0, 8)}'),
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _loadOrderDetails,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Widget de suivi
                  OrderTrackingWidget(
                    order: _order!,
                    onConfirmDelivery: _confirmDelivery,
                    onCancelOrder: _cancelOrder,
                    onContactVendor: _isVendor ? null : _contactVendor,
                  ),

                  const SizedBox(height: 24),

                  // QR Code pour pickup (client montre son QR au vendeur)
                  if (_shouldShowPickupQRCode()) _buildPickupQRCodeSection(),

                  // Scanner QR du livreur pour les livraisons (client scanne le QR du livreur)
                  if (_shouldShowScanDeliveryQR())
                    _buildScanDeliveryQRSection(),

                  // Adresse de livraison/retrait
                  _buildAddressSection(),

                  const SizedBox(height: 24),

                  // Articles commandés
                  _buildOrderItems(),

                  const SizedBox(height: 24),

                  // Récapitulatif paiement
                  _buildPaymentSummary(),

                  const SizedBox(height: 100),
                ],
              ),
            ),
          ),

          // Overlay de chargement
          if (_isProcessing)
            Container(
              color: Colors.black26,
              child: const Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }

  Widget _buildAddressSection() {
    final deliveryMode =
        _order!['delivery_mode'] as String? ??
        _order!['delivery_type'] as String? ??
        'delivery';
    final deliveryAddress =
        _order!['delivery_address'] as String? ??
        _order!['pickup_address'] as String?;
    final status = _order!['status'] as String?;

    // Pour le pickup, utiliser l'adresse de la boutique
    String? displayAddress;
    if (deliveryMode == 'pickup' && _orderShops.isNotEmpty) {
      // Afficher les adresses des boutiques
      displayAddress = _orderShops
          .map((shop) => shop['address'] ?? shop['name'])
          .join('\n');
    } else {
      displayAddress = deliveryAddress;
    }

    // Debug: afficher les valeurs
    debugPrint(
      '🔍 delivery_mode: $deliveryMode, status: $status, shops: ${_orderShops.length}',
    );

    // Vérifier si on doit afficher le bouton de suivi GPS (pour livreur AlDi)
    final showTrackingButton =
        deliveryMode == 'aldi_delivery' &&
        [
          'assigned',
          'in_transit',
          'picked_up',
          'going_to_pickup',
          'at_pickup',
          'at_delivery',
        ].contains(status);

    // Afficher le bouton de navigation seulement si pas terminé/annulé
    final isCompleted =
        status == 'completed' ||
        status == 'delivered' ||
        status == 'cancelled' ||
        status == 'refunded';
    final showNavigationButton =
        !isCompleted &&
        (deliveryMode == 'pickup' ||
            deliveryMode == 'vendor_delivery' ||
            deliveryMode == 'delivery') &&
        _orderShops.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                deliveryMode == 'pickup'
                    ? Icons.store
                    : deliveryMode == 'aldi_delivery'
                    ? Icons.local_shipping
                    : Icons.location_on,
                color: deliveryMode == 'pickup'
                    ? Colors.green
                    : deliveryMode == 'aldi_delivery'
                    ? Colors.blue
                    : AppTheme.primaryColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  deliveryMode == 'pickup'
                      ? 'Retrait en boutique'
                      : deliveryMode == 'aldi_delivery'
                      ? 'Livreur AlDi'
                      : 'Livraison vendeur',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
              if (deliveryMode == 'aldi_delivery')
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'SUIVI GPS',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            displayAddress ?? 'Adresse non spécifiée',
            style: TextStyle(color: Colors.grey[600]),
          ),

          // Bouton de suivi GPS pour livraison AlDi
          if (showTrackingButton) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  context.push(
                    '/order/${widget.orderId}/tracking?role=customer',
                  );
                },
                icon: const Icon(Icons.gps_fixed),
                label: const Text('Suivre en temps réel'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),

            // Bouton pour contacter le livreur
            if (_deliveryAssignment != null &&
                _deliveryAssignment!['delivery_persons'] != null) ...[
              const SizedBox(height: 12),
              _buildContactDelivererButton(),
            ],
          ],

          // Bouton de navigation vers la boutique pour retrait
          if (showNavigationButton) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _navigateToVendor(),
                icon: const Icon(Icons.navigation),
                label: Text(
                  deliveryMode == 'pickup'
                      ? 'Itinéraire vers la boutique'
                      : 'Voir la boutique sur la carte',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ],

          // Preuve de retrait/livraison pour commandes terminées
          if (isCompleted && status != 'cancelled' && status != 'refunded')
            _buildCompletionProof(deliveryMode),

          if (_order!['notes'] != null &&
              _order!['notes'].toString().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.notes, size: 16, color: Colors.grey),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _order!['notes'],
                      style: const TextStyle(
                        fontSize: 13,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOrderItems() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.shopping_bag, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Articles',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const Spacer(),
              Text(
                '${_orderItems.length} article(s)',
                style: TextStyle(color: Colors.grey[600], fontSize: 13),
              ),
            ],
          ),
          const Divider(height: 24),
          ..._orderItems.map((item) => _buildOrderItemTile(item)),
        ],
      ),
    );
  }

  Widget _buildOrderItemTile(Map<String, dynamic> item) {
    final product = item['product'] as Map<String, dynamic>?;
    final imageUrls = product?['image_urls'] as List?;
    final imageUrl = imageUrls?.isNotEmpty == true ? imageUrls!.first : null;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          // Image
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: imageUrl != null
                ? Image.network(
                    imageUrl,
                    width: 60,
                    height: 60,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      width: 60,
                      height: 60,
                      color: Colors.grey[200],
                      child: const Icon(Icons.image),
                    ),
                  )
                : Container(
                    width: 60,
                    height: 60,
                    color: Colors.grey[200],
                    child: const Icon(Icons.image),
                  ),
          ),
          const SizedBox(width: 12),

          // Détails
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product?['name'] ?? 'Produit',
                  style: const TextStyle(fontWeight: FontWeight.w500),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                // Variantes
                _buildVariantChips(item),
                Text(
                  '${item['price']} FCFA × ${item['quantity']}',
                  style: TextStyle(color: Colors.grey[600], fontSize: 13),
                ),
              ],
            ),
          ),

          // Total
          Text(
            '${((item['price'] ?? 0) * (item['quantity'] ?? 1)).toInt()} F',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _buildVariantChips(Map<String, dynamic> item) {
    final variants = <String>[];

    if (item['selected_color'] != null &&
        item['selected_color'].toString().isNotEmpty) {
      variants.add(item['selected_color']);
    }
    if (item['selected_size'] != null &&
        item['selected_size'].toString().isNotEmpty) {
      variants.add('Taille: ${item['selected_size']}');
    }
    if (item['selected_shoes_size'] != null &&
        item['selected_shoes_size'].toString().isNotEmpty) {
      variants.add('Pointure: ${item['selected_shoes_size']}');
    }

    if (variants.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Wrap(
        spacing: 4,
        children: variants
            .map(
              (v) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  v,
                  style: TextStyle(fontSize: 10, color: AppTheme.primaryColor),
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildCompletionProof(String deliveryMode) {
    final completedAt = _order!['completed_at'] ?? _order!['updated_at'];
    final deliveredAt = _order!['delivered_at'] ?? _order!['updated_at'];
    final status = _order!['status'] as String?;
    final pickupCode = _order!['pickup_code'] as String?;
    final deliveryProofPhoto = _order!['delivery_proof_photo'] as String?;
    final deliveryGpsLat = _order!['delivery_gps_lat'];
    final deliveryGpsLng = _order!['delivery_gps_lng'];

    // Parser la date
    DateTime? dateTime;
    if (completedAt != null) {
      dateTime = DateTime.tryParse(completedAt.toString());
    } else if (deliveredAt != null) {
      dateTime = DateTime.tryParse(deliveredAt.toString());
    }

    final formattedDate = dateTime != null
        ? '${dateTime.day.toString().padLeft(2, '0')}/${dateTime.month.toString().padLeft(2, '0')}/${dateTime.year}'
        : 'Date inconnue';
    final formattedTime = dateTime != null
        ? '${dateTime.hour.toString().padLeft(2, '0')}h${dateTime.minute.toString().padLeft(2, '0')}'
        : '';

    final isPickup = deliveryMode == 'pickup';
    final shopName = _orderShops.isNotEmpty
        ? _orderShops.first['name'] ?? 'Boutique'
        : 'Boutique';

    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.green.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // En-tête avec icône de succès
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.verified,
                  color: Colors.green,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isPickup ? 'Commande retirée' : 'Commande livrée',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Colors.green,
                      ),
                    ),
                    if (status == 'completed')
                      const Text(
                        'Paiement libéré au vendeur',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 16),

          // Détails du retrait/livraison
          _buildProofDetail(
            icon: Icons.calendar_today,
            label: 'Date',
            value: formattedDate,
          ),
          const SizedBox(height: 8),
          _buildProofDetail(
            icon: Icons.access_time,
            label: 'Heure',
            value: formattedTime,
          ),
          const SizedBox(height: 8),
          _buildProofDetail(
            icon: isPickup ? Icons.store : Icons.location_on,
            label: isPickup ? 'Boutique' : 'Adresse',
            value: isPickup
                ? shopName
                : (_order!['delivery_address'] ?? 'Non spécifiée'),
          ),

          // Code de retrait (pour pickup)
          if (isPickup && pickupCode != null) ...[
            const SizedBox(height: 8),
            _buildProofDetail(
              icon: Icons.qr_code,
              label: 'Code scanné',
              value: pickupCode,
              valueColor: Colors.green,
            ),
          ],

          // Validation GPS (pour livraison)
          if (!isPickup &&
              deliveryGpsLat != null &&
              deliveryGpsLng != null) ...[
            const SizedBox(height: 8),
            _buildProofDetail(
              icon: Icons.gps_fixed,
              label: 'Position GPS',
              value: 'Validée ✓',
              valueColor: Colors.green,
            ),
          ],

          // Photo de preuve (si disponible)
          if (deliveryProofPhoto != null && deliveryProofPhoto.isNotEmpty) ...[
            const SizedBox(height: 16),
            GestureDetector(
              onTap: () => _showProofPhoto(deliveryProofPhoto),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  children: [
                    Icon(Icons.photo_camera, color: Colors.grey[600]),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Photo de preuve de livraison',
                        style: TextStyle(fontSize: 14),
                      ),
                    ),
                    Icon(Icons.chevron_right, color: Colors.grey[400]),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProofDetail({
    required IconData icon,
    required String label,
    required String value,
    Color? valueColor,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Colors.grey[600]),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(fontSize: 13, color: Colors.grey[600]),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: valueColor ?? Colors.black87,
            ),
          ),
        ),
      ],
    );
  }

  void _showProofPhoto(String photoUrl) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              title: const Text('Preuve de livraison'),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Image.network(
              photoUrl,
              fit: BoxFit.contain,
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return const Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(),
                );
              },
              errorBuilder: (context, error, stackTrace) {
                return const Padding(
                  padding: EdgeInsets.all(40),
                  child: Column(
                    children: [
                      Icon(Icons.error, size: 48, color: Colors.red),
                      SizedBox(height: 8),
                      Text('Impossible de charger l\'image'),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentSummary() {
    final total = _order!['total_amount'] ?? 0;
    final paymentMethod = _order!['payment_method'] ?? 'cash';
    final deliveryMode = _order!['delivery_mode'] ?? 'delivery';

    String paymentLabel;
    IconData paymentIcon;
    Color paymentColor;

    switch (paymentMethod) {
      case 'orange_money':
        paymentLabel = 'Orange Money';
        paymentIcon = Icons.phone_android;
        paymentColor = Colors.orange;
        break;
      case 'moov_money':
        paymentLabel = 'Moov Money';
        paymentIcon = Icons.phone_android;
        paymentColor = Colors.blue;
        break;
      case 'wave':
        paymentLabel = 'Wave';
        paymentIcon = Icons.phone_android;
        paymentColor = Colors.purple;
        break;
      default:
        paymentLabel = 'Espèces';
        paymentIcon = Icons.money;
        paymentColor = Colors.teal;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.payment, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Paiement',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ],
          ),
          const Divider(height: 24),
          Row(
            children: [
              Icon(paymentIcon, color: paymentColor),
              const SizedBox(width: 8),
              Text(paymentLabel),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lock, size: 12, color: Colors.green),
                    SizedBox(width: 4),
                    Text(
                      'Sécurisé',
                      style: TextStyle(fontSize: 12, color: Colors.green),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Sous-total'),
              Text('${(total is num ? total.toInt() : 0)} FCFA'),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(deliveryMode == 'pickup' ? 'Retrait' : 'Livraison'),
              Text(
                deliveryMode == 'pickup' ? 'Gratuit' : 'À convenir',
                style: TextStyle(
                  color: deliveryMode == 'pickup' ? Colors.green : Colors.grey,
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              Text(
                '${(total is num ? total.toInt() : 0)} FCFA',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                  color: AppTheme.primaryColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Vérifie si on doit afficher le QR code de vérification
  /// PICKUP: Client montre son QR au vendeur
  /// LIVRAISON: Client scanne le QR du livreur
  bool _shouldShowPickupQRCode() {
    if (_order == null) return false;

    final deliveryMode =
        _order!['delivery_mode'] as String? ??
        _order!['delivery_type'] as String?;
    final status = _order!['status'] as String?;

    // Afficher le QR UNIQUEMENT pour le pickup (retrait en boutique)
    // Pour les livraisons, c'est le client qui scanne le QR du livreur
    return deliveryMode == 'pickup' &&
        ['preparing', 'ready_pickup'].contains(status);
  }

  /// Vérifie si on doit afficher le bouton scanner QR du livreur
  /// Pour les livraisons: le client scanne le QR du livreur pour confirmer réception
  /// Le scan apparaît uniquement quand le livreur est arrivé avec la commande
  bool _shouldShowScanDeliveryQR() {
    if (_order == null) return false;

    final deliveryMode =
        _order!['delivery_mode'] as String? ??
        _order!['delivery_type'] as String?;
    final status = _order!['status'] as String?;

    // Afficher le scanner QR pour les livraisons quand le livreur est arrivé
    // Statuts valides: shipped (en route), in_transit (en transit)
    // Le livreur montre son QR au client qui le scanne
    return deliveryMode != 'pickup' &&
        ['shipped', 'in_transit'].contains(status);
  }

  /// Construit la section QR code pour le PICKUP (client montre son QR au vendeur)
  Widget _buildPickupQRCodeSection() {
    final status = _order!['status'] as String?;
    final existingCode = _order!['pickup_verification_code'] as String?;

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.green.shade50, Colors.teal.shade50],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.green.shade200),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.green,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.qr_code_2,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Code de retrait',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      status == 'ready_pickup'
                          ? '🎉 Commande prête ! Montrez ce code au vendeur'
                          : 'Gardez ce code pour le retrait en boutique',
                      style: TextStyle(color: Colors.grey[700], fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // Bouton pour afficher/générer le QR code
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _showPickupQRCode(existingCode),
              icon: const Icon(Icons.qr_code),
              label: Text(
                existingCode != null
                    ? 'Afficher mon QR code'
                    : 'Générer mon QR code',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Info de sécurité
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(Icons.security, color: Colors.green.shade700, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Ce code est unique et sécurisé. Ne le partagez qu\'au vendeur.',
                    style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Section pour scanner le QR du livreur (livraisons uniquement)
  Widget _buildScanDeliveryQRSection() {
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.blue.shade50, Colors.indigo.shade50],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.blue,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.qr_code_scanner,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Confirmer la réception',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      '🚚 Livreur arrivé ! Scannez son QR code',
                      style: TextStyle(color: Colors.grey[700], fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // Bouton pour scanner le QR du livreur
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _scanDeliveryQRCode,
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('📱 Scanner le QR du livreur'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Info de sécurité
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(Icons.security, color: Colors.blue.shade700, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Le scan confirme que vous avez bien reçu votre commande.',
                    style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Scanner le QR code du livreur pour confirmer la réception
  Future<void> _scanDeliveryQRCode() async {
    // Ouvrir le scanner
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _ClientQRScannerDialog(orderId: widget.orderId),
    );

    if (result == null) return; // Annulé

    setState(() => _isProcessing = true);

    try {
      Map<String, dynamic> verification;

      // Extraire le numéro de commande (soit du QR, soit saisi manuellement)
      String? orderNumber;

      if (result.startsWith('MANUAL:')) {
        // Code saisi manuellement
        orderNumber = result.substring(7); // Enlever le préfixe "MANUAL:"
      } else {
        // QR code scanné - parser pour extraire le numéro de commande
        orderNumber = DeliveryVerificationService.parseQRCode(result);
      }

      if (orderNumber == null) {
        if (mounted) {
          setState(() => _isProcessing = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('QR code non reconnu. Essayez la saisie manuelle.'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      // Utiliser la méthode unifiée
      verification = await DeliveryVerificationService.verifyByOrderNumber(
        orderNumber: orderNumber,
        verifierId: _supabase.auth.currentUser!.id,
        role: 'client',
      );

      if (mounted) {
        setState(() => _isProcessing = false);

        if (verification['success']) {
          // Succès ! Afficher confirmation
          await showDialog(
            context: context,
            builder: (context) => AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.green.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_circle,
                      color: Colors.green,
                      size: 64,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Commande reçue !',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Merci d\'avoir confirmé la réception de votre commande.\nLe paiement a été libéré au vendeur.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                  ),
                ],
              ),
              actions: [
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      _loadOrderDetails(); // Recharger pour voir le nouveau statut
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text('Super !'),
                  ),
                ),
              ],
            ),
          );
        } else {
          // Erreur
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.error, color: Colors.white),
                  const SizedBox(width: 8),
                  Expanded(child: Text('${verification['error']}')),
                ],
              ),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 4),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ErrorHandler.showError(context, e);
      }
    }
  }

  /// Affiche le QR code de retrait dans un dialogue
  Future<void> _showPickupQRCode(String? existingCode) async {
    setState(() => _isProcessing = true);

    try {
      String qrData;
      String verificationCode;

      if (existingCode != null) {
        // Utiliser le code existant
        verificationCode = existingCode;
        qrData =
            '{"type":"YIIKA_PICKUP","orderId":"${widget.orderId}","code":"$existingCode"}';
      } else {
        // Générer un nouveau code
        final result = await DeliveryVerificationService.generatePickupQRCode(
          orderId: widget.orderId,
          clientId: _supabase.auth.currentUser!.id,
        );

        if (!result['success']) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(result['error'] ?? 'Erreur de génération'),
              ),
            );
          }
          return;
        }

        qrData = result['qrData'];
        verificationCode = result['code'];

        // Recharger pour avoir le code
        _loadOrderDetails();
      }

      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: PickupQRCodeWidget(
                qrData: qrData,
                orderId: widget.orderId,
                verificationCode: verificationCode,
              ),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    } finally {
      setState(() => _isProcessing = false);
    }
  }
}

/// Dialog pour scanner le QR code du livreur (côté client) avec option saisie manuelle
class _ClientQRScannerDialog extends StatefulWidget {
  final String orderId;

  const _ClientQRScannerDialog({required this.orderId});

  @override
  State<_ClientQRScannerDialog> createState() => _ClientQRScannerDialogState();
}

class _ClientQRScannerDialogState extends State<_ClientQRScannerDialog> {
  final MobileScannerController _controller = MobileScannerController();
  final TextEditingController _manualCodeController = TextEditingController();
  bool _hasScanned = false;
  bool _showManualInput = false;

  // Numéro de commande attendu
  String get _expectedOrderNumber {
    return widget.orderId.length >= 8
        ? widget.orderId.substring(0, 8).toUpperCase()
        : widget.orderId.toUpperCase();
  }

  @override
  void dispose() {
    _controller.dispose();
    _manualCodeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      child: Container(
        constraints: const BoxConstraints(maxHeight: 600),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.green[600],
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(12),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _showManualInput ? Icons.tag : Icons.qr_code_scanner,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _showManualInput
                          ? 'Saisir le numéro'
                          : 'Confirmer la réception',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: Colors.white),
                  ),
                ],
              ),
            ),

            if (_showManualInput) ...[
              // Mode saisie manuelle
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    // Info sur le numéro attendu
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.blue[50],
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            color: Colors.blue[700],
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Votre numéro de commande est #$_expectedOrderNumber',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.blue[800],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    TextField(
                      controller: _manualCodeController,
                      decoration: InputDecoration(
                        labelText: 'Numéro de commande du livreur',
                        hintText: 'Ex: #A1B2C3D4',
                        prefixIcon: const Icon(Icons.tag),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        filled: true,
                        fillColor: Colors.grey[100],
                      ),
                      textCapitalization: TextCapitalization.characters,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 18,
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(height: 20),

                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          final code = _manualCodeController.text.trim();
                          if (code.isNotEmpty) {
                            Navigator.pop(context, 'MANUAL:$code');
                          }
                        },
                        icon: const Icon(Icons.check),
                        label: const Text('Confirmer la réception'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    TextButton.icon(
                      onPressed: () => setState(() => _showManualInput = false),
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('Revenir au scanner'),
                    ),
                  ],
                ),
              ),
            ] else ...[
              // Scanner
              Expanded(
                child: MobileScanner(
                  controller: _controller,
                  onDetect: (capture) {
                    if (_hasScanned) return;

                    final List<Barcode> barcodes = capture.barcodes;
                    for (final barcode in barcodes) {
                      if (barcode.rawValue != null) {
                        _hasScanned = true;
                        Navigator.pop(context, barcode.rawValue);
                        break;
                      }
                    }
                  },
                ),
              ),

              // Instructions
              Container(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    // Numéro de commande affiché
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.green[50],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.green[200]!),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.tag, color: Colors.green[700], size: 18),
                          const SizedBox(width: 8),
                          Text(
                            'Commande #$_expectedOrderNumber',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.green[800],
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    Text(
                      'Scannez le QR code affiché par le livreur',
                      style: TextStyle(color: Colors.grey[700]),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),

                    // Bouton saisie manuelle
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _showManualInput = true),
                      icon: const Icon(Icons.tag, size: 18),
                      label: const Text('Saisir le numéro manuellement'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.orange,
                        side: const BorderSide(color: Colors.orange),
                      ),
                    ),
                    const SizedBox(height: 8),

                    OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Annuler'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
