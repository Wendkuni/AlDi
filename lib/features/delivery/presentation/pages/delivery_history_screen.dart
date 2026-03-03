import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/services/delivery_verification_service.dart';

class DeliveryHistoryScreen extends StatefulWidget {
  final bool showBottomNav;

  const DeliveryHistoryScreen({super.key, this.showBottomNav = true});

  @override
  State<DeliveryHistoryScreen> createState() => _DeliveryHistoryScreenState();
}

class _DeliveryHistoryScreenState extends State<DeliveryHistoryScreen> {
  final _supabase = Supabase.instance.client;

  bool _isLoading = true;
  List<Map<String, dynamic>> _deliveries = [];
  String _filter = 'in_progress'; // in_progress, delivered, all
  Map<String, dynamic>? _deliveryPerson;

  @override
  void initState() {
    super.initState();
    _checkStatusAndLoad();
  }

  Future<void> _checkStatusAndLoad() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        if (mounted) context.go('/login');
        return;
      }

      final profile = await _supabase
          .from('delivery_persons')
          .select()
          .eq('user_id', user.id)
          .maybeSingle();

      if (profile == null || profile['status'] != 'active') {
        if (mounted) context.go('/delivery/pending');
        return;
      }

      _deliveryPerson = profile;
      _loadHistory();
    } catch (e) {
      if (mounted) context.go('/delivery/pending');
    }
  }

  Future<void> _loadHistory() async {
    setState(() => _isLoading = true);

    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      if (_deliveryPerson == null) {
        _deliveryPerson = await _supabase
            .from('delivery_persons')
            .select()
            .eq('user_id', user.id)
            .single();
      }

      final profileId = _deliveryPerson!['id'];

      // Étape 1: Charger les assignments SANS jointure complexe
      List<dynamic> rawAssignments;

      if (_filter == 'in_progress') {
        rawAssignments = await _supabase
            .from('delivery_assignments')
            .select('*')
            .eq('delivery_person_id', profileId)
            .inFilter('status', [
              'assigned',
              'picked_up',
              'in_transit',
              'arrived',
            ])
            .order('assigned_at', ascending: false)
            .limit(50);
      } else if (_filter == 'delivered') {
        rawAssignments = await _supabase
            .from('delivery_assignments')
            .select('*')
            .eq('delivery_person_id', profileId)
            .eq('status', 'delivered')
            .order('delivered_at', ascending: false)
            .limit(50);
      } else {
        rawAssignments = await _supabase
            .from('delivery_assignments')
            .select('*')
            .eq('delivery_person_id', profileId)
            .inFilter('status', [
              'assigned',
              'picked_up',
              'in_transit',
              'arrived',
              'delivered',
            ])
            .order('created_at', ascending: false)
            .limit(50);
      }

      debugPrint('📋 Historique [$_filter]: ${rawAssignments.length} assignments trouvés');

      // Étape 2: Enrichir chaque assignment avec les données order + shop
      final List<Map<String, dynamic>> enriched = [];

      for (final assignment in List<Map<String, dynamic>>.from(rawAssignments)) {
        final orderId = assignment['order_id'];
        if (orderId == null) continue;

        try {
          final order = await _supabase
              .from('orders')
              .select('*')
              .eq('id', orderId)
              .maybeSingle();

          if (order == null) continue;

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
          enriched.add(assignment);
        } catch (e) {
          debugPrint('  ❌ Erreur enrichissement order $orderId: $e');
        }
      }

      _deliveries = enriched;
      debugPrint('✅ Historique: ${_deliveries.length} livraisons enrichies');
    } catch (e) {
      debugPrint('Erreur chargement historique: $e');
    }

    if (mounted) setState(() => _isLoading = false);
  }

  // ============ ACTIONS DE GESTION ============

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

  /// Confirmer la récupération du colis (scan QR du vendeur)
  Future<void> _confirmPickup(Map<String, dynamic> delivery) async {
    final orderId = delivery['orders']?['id'] ?? delivery['order_id'];
    final assignmentId = delivery['id'];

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
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(result['message'] ?? '✅ Colis récupéré ! Direction le client 🚗'),
                backgroundColor: Colors.green,
                duration: const Duration(seconds: 3),
              ),
            );
            _loadHistory();
          }
        },
      ),
    );
  }

  /// Confirmer la livraison (afficher QR pour le client)
  Future<void> _confirmDelivery(Map<String, dynamic> delivery) async {
    final orderId = delivery['orders']?['id'] ?? delivery['order_id'];
    final orderNumber = orderId.toString().substring(0, 8).toUpperCase();
    final assignmentId = delivery['id'];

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
          if (mounted) {
            Navigator.pop(ctx);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('🎉 Commande remise au client ! Bien joué'),
                backgroundColor: Colors.green,
                duration: Duration(seconds: 3),
              ),
            );
            _loadHistory();
          }
        },
      ),
    );
  }

  // ============ BUILD ============

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Historique')),
      body: Column(
        children: [
          // Filtres
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                _buildFilterChip('En cours', 'in_progress', Icons.local_shipping, Colors.orange),
                const SizedBox(width: 8),
                _buildFilterChip('Livrées', 'delivered', Icons.check_circle, Colors.green),
                const SizedBox(width: 8),
                _buildFilterChip('Tout', 'all', Icons.list, Colors.blue),
              ],
            ),
          ),

          // Liste
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _deliveries.isEmpty
                    ? _buildEmptyState()
                    : RefreshIndicator(
                        onRefresh: _loadHistory,
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: _deliveries.length,
                          itemBuilder: (context, index) {
                            final delivery = _deliveries[index];
                            final status = delivery['status'] ?? '';
                            final bool isInProgress = [
                              'assigned', 'picked_up', 'in_transit', 'arrived',
                            ].contains(status);

                            if (isInProgress) {
                              return _buildManagementCard(delivery);
                            }
                            return _buildSimpleCard(delivery);
                          },
                        ),
                      ),
          ),
        ],
      ),
      bottomNavigationBar: widget.showBottomNav ? _buildBottomNav() : null,
    );
  }

  Widget _buildFilterChip(String label, String value, IconData icon, Color color) {
    final isSelected = _filter == value;
    return FilterChip(
      avatar: Icon(icon, size: 18, color: isSelected ? color : Colors.grey),
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        setState(() => _filter = value);
        _loadHistory();
      },
      selectedColor: color.withOpacity(0.2),
      checkmarkColor: color,
      labelStyle: TextStyle(
        color: isSelected ? color : Colors.grey[700],
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
      ),
    );
  }

  Widget _buildEmptyState() {
    String message;
    String subtitle;
    IconData icon;

    if (_filter == 'in_progress') {
      message = 'Aucune livraison en cours';
      subtitle = 'Acceptez une livraison depuis l\'accueil';
      icon = Icons.local_shipping_outlined;
    } else if (_filter == 'delivered') {
      message = 'Aucune livraison terminée';
      subtitle = 'Vos livraisons complétées apparaîtront ici';
      icon = Icons.check_circle_outline;
    } else {
      message = 'Aucune livraison';
      subtitle = 'Votre historique apparaîtra ici';
      icon = Icons.history;
    }

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 64, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text(message, style: TextStyle(fontSize: 18, color: Colors.grey[600])),
          const SizedBox(height: 8),
          Text(subtitle, style: TextStyle(color: Colors.grey[500])),
          if (_filter == 'in_progress') ...[
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => context.go('/delivery/dashboard'),
              icon: const Icon(Icons.home),
              label: const Text('Aller à l\'accueil'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============ CARTE DE GESTION (En cours) ============

  Widget _buildManagementCard(Map<String, dynamic> delivery) {
    final order = delivery['orders'] as Map<String, dynamic>? ?? {};
    final shop = order['shops'] as Map<String, dynamic>?;
    final status = delivery['status'] ?? 'assigned';
    final isPickedUp = status == 'picked_up' || status == 'in_transit';

    final shopName = shop?['name'] ?? 'Boutique';
    final shopAddress = shop?['address'] ?? '';
    final shopPhone = shop?['phone']?.toString();
    final shopLat = shop?['latitude']?.toDouble();
    final shopLng = shop?['longitude']?.toDouble();

    final customerName = order['customer_name'] ?? 'Client';
    final customerPhone = order['customer_phone']?.toString();
    final deliveryAddress = _getDeliveryAddress(order);
    final deliveryLat = order['delivery_latitude']?.toDouble();
    final deliveryLng = order['delivery_longitude']?.toDouble();

    final fee = delivery['delivery_fee'] ?? order['delivery_fee'] ?? 0;
    final earnings = (fee * 0.8).toStringAsFixed(0);

    final orderId = order['id']?.toString() ?? '';
    final orderNumber = orderId.length >= 8
        ? orderId.substring(0, 8).toUpperCase()
        : orderId.toUpperCase();

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isPickedUp ? Colors.green.withOpacity(0.3) : Colors.orange.withOpacity(0.3),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isPickedUp ? Colors.green : Colors.orange).withOpacity(0.1),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header - étape actuelle
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isPickedUp
                    ? [Colors.green[600]!, Colors.green[400]!]
                    : [Colors.orange[600]!, Colors.orange[400]!],
              ),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            ),
            child: Row(
              children: [
                Icon(
                  isPickedUp ? Icons.directions_car : Icons.store,
                  color: Colors.white,
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isPickedUp ? 'En route vers le client' : 'À récupérer',
                        style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16,
                        ),
                      ),
                      Text(
                        '#$orderNumber',
                        style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 12),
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
                  child: Text(
                    '$earnings F',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Itinéraire : boutique → client
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      children: [
                        Container(
                          width: 12, height: 12,
                          decoration: BoxDecoration(
                            color: isPickedUp ? Colors.green : Colors.orange,
                            shape: BoxShape.circle,
                          ),
                        ),
                        Container(width: 2, height: 30, color: Colors.grey[300]),
                        Icon(Icons.location_on, color: Colors.green[700], size: 16),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  shopName,
                                  style: TextStyle(
                                    color: isPickedUp ? Colors.grey : Colors.black87,
                                    fontWeight: isPickedUp ? FontWeight.normal : FontWeight.bold,
                                    fontSize: 14,
                                    decoration: isPickedUp ? TextDecoration.lineThrough : null,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (!isPickedUp && shopPhone != null) ...[
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: () => _callPhone(shopPhone),
                                  child: Icon(Icons.phone, size: 18, color: Colors.blue[600]),
                                ),
                              ],
                            ],
                          ),
                          if (!isPickedUp && shopAddress.isNotEmpty)
                            Text(shopAddress, style: TextStyle(color: Colors.grey[600], fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '$customerName - $deliveryAddress',
                                  style: TextStyle(
                                    fontWeight: isPickedUp ? FontWeight.bold : FontWeight.normal,
                                    fontSize: 14,
                                    color: isPickedUp ? Colors.black87 : Colors.grey[700],
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isPickedUp && customerPhone != null) ...[
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: () => _callPhone(customerPhone),
                                  child: Icon(Icons.phone, size: 18, color: Colors.blue[600]),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Bouton naviguer
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      if (isPickedUp) {
                        _openNavigation(deliveryLat, deliveryLng, deliveryAddress);
                      } else {
                        _openNavigation(shopLat, shopLng, shopAddress.isNotEmpty ? shopAddress : shopName);
                      }
                    },
                    icon: const Icon(Icons.navigation, size: 20),
                    label: Text(isPickedUp ? 'Naviguer vers le client' : 'Naviguer vers la boutique'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isPickedUp ? Colors.green[700] : Colors.orange[700],
                      side: BorderSide(color: isPickedUp ? Colors.green[300]! : Colors.orange[300]!),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // Bouton d'action principal (QR scan)
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      if (isPickedUp) {
                        _confirmDelivery(delivery);
                      } else {
                        _confirmPickup(delivery);
                      }
                    },
                    icon: Icon(
                      isPickedUp ? Icons.qr_code_2 : Icons.qr_code_scanner,
                      size: 24,
                    ),
                    label: Text(
                      isPickedUp ? 'Confirmer la livraison (QR)' : 'J\'ai récupéré le colis (QR)',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isPickedUp ? Colors.green : Colors.orange,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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

  // ============ CARTE SIMPLE (Livrées / Annulées) ============

  Widget _buildSimpleCard(Map<String, dynamic> delivery) {
    final order = delivery['orders'] as Map<String, dynamic>? ?? {};
    final fee = delivery['delivery_fee'] ?? 0;
    final myEarnings = fee * 0.8;
    final status = delivery['status'] ?? 'unknown';

    final orderId = order['id']?.toString() ?? '';
    String orderNumber;
    if (order['order_number'] != null && order['order_number'].toString().isNotEmpty) {
      orderNumber = order['order_number'].toString();
    } else if (orderId.length >= 8) {
      orderNumber = orderId.substring(0, 8).toUpperCase();
    } else {
      orderNumber = orderId.isNotEmpty ? orderId.toUpperCase() : 'N/A';
    }

    final createdAt = DateTime.tryParse(delivery['created_at'] ?? '');
    final dateStr = createdAt != null
        ? DateFormat('dd/MM/yyyy HH:mm').format(createdAt)
        : 'Date inconnue';

    final statusInfo = _getStatusInfo(status);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: (statusInfo['color'] as Color).withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(statusInfo['icon'] as IconData, size: 14, color: statusInfo['color'] as Color),
                      const SizedBox(width: 4),
                      Text(
                        statusInfo['label'] as String,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: statusInfo['color'] as Color),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Text(dateStr, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('#$orderNumber', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.store, size: 14, color: Colors.grey[600]),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              order['shops']?['name'] ?? 'Boutique',
                              style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${myEarnings.toStringAsFixed(0)} FCFA',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.green[700]),
                    ),
                    Text('Gagné', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.location_on, size: 14, color: Colors.orange[700]),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    _getDeliveryAddress(order),
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ============ HELPERS ============

  Map<String, dynamic> _getStatusInfo(String status) {
    switch (status) {
      case 'assigned':
        return {'label': 'À récupérer', 'color': Colors.orange, 'icon': Icons.store};
      case 'picked_up':
        return {'label': 'Récupéré', 'color': Colors.blue, 'icon': Icons.inventory_2};
      case 'in_transit':
        return {'label': 'En livraison', 'color': Colors.purple, 'icon': Icons.local_shipping};
      case 'arrived':
        return {'label': 'Arrivé', 'color': Colors.teal, 'icon': Icons.location_on};
      case 'delivered':
        return {'label': 'Livrée', 'color': Colors.green, 'icon': Icons.check_circle};
      case 'cancelled':
        return {'label': 'Annulée', 'color': Colors.red, 'icon': Icons.cancel};
      default:
        return {'label': 'Inconnu', 'color': Colors.grey, 'icon': Icons.help};
    }
  }

  String _getDeliveryAddress(Map<String, dynamic> order) {
    final deliveryAddress = order['delivery_address'];
    if (deliveryAddress is Map) {
      return deliveryAddress['address']?.toString() ?? 'Adresse non spécifiée';
    } else if (deliveryAddress is String && deliveryAddress.isNotEmpty) {
      return deliveryAddress;
    }
    return 'Adresse non spécifiée';
  }

  Widget _buildBottomNav() {
    return BottomNavigationBar(
      currentIndex: 1,
      onTap: (index) {
        switch (index) {
          case 0:
            context.go('/delivery/dashboard');
            break;
          case 1:
            break;
          case 2:
            context.push('/delivery/earnings');
            break;
        }
      },
      items: const [
        BottomNavigationBarItem(icon: Icon(Icons.dashboard), label: 'Accueil'),
        BottomNavigationBarItem(icon: Icon(Icons.history), label: 'Historique'),
        BottomNavigationBarItem(icon: Icon(Icons.account_balance_wallet), label: 'Gains'),
      ],
    );
  }
}

// ============================================================
// QR Scanner - Récupération du colis chez le vendeur
// ============================================================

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

    setState(() { _isProcessing = true; _hasScanned = true; });

    try {
      final orderNumber = DeliveryVerificationService.parseQRCode(code);
      if (orderNumber == null) {
        setState(() { _isProcessing = false; _hasScanned = false; });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('❌ QR code non reconnu'), backgroundColor: Colors.red),
          );
        }
        return;
      }
      await _verifyOrderNumber(orderNumber);
    } catch (e) {
      if (mounted) {
        setState(() { _isProcessing = false; _hasScanned = false; });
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
        setState(() { _isProcessing = false; _hasScanned = false; });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result['error'] ?? 'Erreur de vérification'), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() { _isProcessing = false; _hasScanned = false; });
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
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40, height: 4,
            decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
          ),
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
                  child: const Icon(Icons.qr_code_scanner, color: Colors.orange),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Scanner le QR du vendeur', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      Text('Scannez le QR pour confirmer la récupération', style: TextStyle(fontSize: 12, color: Colors.grey)),
                    ],
                  ),
                ),
                IconButton(onPressed: null, icon: const SizedBox()),
                IconButton(onPressed: null, icon: const Icon(Icons.close)),
              ],
            ),
          ),
          Expanded(child: _showManualInput ? _buildManualInput() : _buildScanner()),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                if (!_showManualInput)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(onPressed: () => _scannerController.toggleTorch(), icon: const Icon(Icons.flashlight_on)),
                      const SizedBox(width: 32),
                      IconButton(onPressed: () => _scannerController.switchCamera(), icon: const Icon(Icons.cameraswitch)),
                    ],
                  ),
                TextButton.icon(
                  onPressed: () => setState(() => _showManualInput = !_showManualInput),
                  icon: Icon(_showManualInput ? Icons.qr_code_scanner : Icons.keyboard),
                  label: Text(_showManualInput ? 'Scanner le QR code' : 'Entrer le code manuellement'),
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
          child: MobileScanner(controller: _scannerController, onDetect: _onDetect),
        ),
        Center(
          child: Container(
            width: 250, height: 250,
            decoration: BoxDecoration(border: Border.all(color: Colors.orange, width: 3), borderRadius: BorderRadius.circular(12)),
          ),
        ),
        if (_isProcessing)
          Container(
            color: Colors.black54,
            child: const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: Colors.white),
                  SizedBox(height: 16),
                  Text('Vérification...', style: TextStyle(color: Colors.white, fontSize: 16)),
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
          const Text('Saisir le numéro de commande', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('Demandez le numéro au vendeur', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey[600])),
          const SizedBox(height: 24),
          TextField(
            controller: _manualCodeController,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, letterSpacing: 3),
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              hintText: 'Ex: $expectedNumber',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Colors.orange, width: 2),
              ),
              prefixText: '#',
              prefixStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isProcessing ? null : _verifyManualCode,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange, foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _isProcessing
                  ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Vérifier', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// QR Code display - Confirmation de livraison au client
// ============================================================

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
  State<_DeliveryConfirmationSheet> createState() => _DeliveryConfirmationSheetState();
}

class _DeliveryConfirmationSheetState extends State<_DeliveryConfirmationSheet> {
  final _supabase = Supabase.instance.client;
  RealtimeChannel? _statusChannel;
  bool _waitingForClient = true;

  @override
  void initState() {
    super.initState();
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
                widget.onConfirmed();
              }
            }
          },
        )
        .subscribe();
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
    if (mounted && _waitingForClient) _checkDeliveryStatus();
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
          Container(
            width: 40, height: 4,
            decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(height: 24),
          const Icon(Icons.qr_code_2, size: 48, color: Colors.green),
          const SizedBox(height: 16),
          const Text('Confirmation de livraison', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(
            'Le client DOIT scanner ce code pour confirmer la réception',
            style: TextStyle(color: Colors.grey[600]),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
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
              eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Colors.green),
              dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Colors.black),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            decoration: BoxDecoration(color: Colors.blue[50], borderRadius: BorderRadius.circular(12)),
            child: Text(
              'Code: #${widget.orderNumber}',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.blue[800], letterSpacing: 2),
            ),
          ),
          const SizedBox(height: 20),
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
                  width: 24, height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.orange),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('En attente du scan client...', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange)),
                      Text('Montrez ce QR code au client', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Fermer (la livraison reste en cours)', style: TextStyle(color: Colors.grey[600])),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
