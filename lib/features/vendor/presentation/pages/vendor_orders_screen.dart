import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/error_handler.dart';
import '../../../../core/utils/navigation_helper.dart';
import '../../../../core/services/delivery_verification_service.dart';

class VendorOrdersScreen extends StatefulWidget {
  const VendorOrdersScreen({super.key});

  @override
  State<VendorOrdersScreen> createState() => _VendorOrdersScreenState();
}

class _VendorOrdersScreenState extends State<VendorOrdersScreen> {
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _orders = [];
  bool _isLoading = true;
  String _selectedStatus = 'all';

  final Map<String, String> _statusLabels = {
    'all': 'Toutes',
    'pending': 'En attente',
    'processing': 'En cours',
    'shipped': 'Expédié',
    'delivered': 'Livré',
    'cancelled': 'Annulé',
  };

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  Future<void> _loadOrders() async {
    setState(() => _isLoading = true);

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('Non authentifié');

      // Requête optimisée avec jointure pour éviter le problème N+1
      var query = _supabase
          .from('orders')
          .select(
            'id, status, total_amount, created_at, updated_at, customer_id, delivery_address, delivery_latitude, delivery_longitude, delivery_mode, items, vendor_id, delivered_at, completed_at, pickup_verification_code, pickup_verified_at, delivery_proof_photo, delivery_verified_lat, delivery_verified_lng, auto_confirmed_at',
          )
          .eq('vendor_id', userId);

      if (_selectedStatus != 'all') {
        query = query.eq('status', _selectedStatus);
      }

      final data = await query
          .order('created_at', ascending: false)
          .limit(50); // Limiter pour performance

      // Récupérer tous les customer_ids uniques
      final customerIds = data
          .map((order) => order['customer_id'])
          .where((id) => id != null)
          .toSet()
          .toList();

      // Une seule requête pour tous les clients
      Map<String, Map<String, dynamic>> customersMap = {};
      if (customerIds.isNotEmpty) {
        final customers = await _supabase
            .from('users')
            .select('id, full_name, email')
            .inFilter('id', customerIds);

        for (var customer in customers) {
          customersMap[customer['id']] = customer;
        }
      }

      // Combiner les données
      final List<Map<String, dynamic>> ordersWithCustomers = data.map((order) {
        return {...order, 'customer': customersMap[order['customer_id']]};
      }).toList();

      setState(() {
        _orders = ordersWithCustomers;
      });
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _updateOrderStatus(String orderId, String newStatus) async {
    try {
      await _supabase
          .from('orders')
          .update({
            'status': newStatus,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', orderId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Statut mis à jour avec succès')),
        );
        _loadOrders();
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    }
  }

  void _showStatusDialog(String orderId, String currentStatus) {
    final deliveryMode =
        _orders.firstWhere(
              (o) => o['id'] == orderId,
              orElse: () => {'delivery_mode': 'delivery'},
            )['delivery_mode']
            as String? ??
        'delivery';

    // Définir les statuts selon le mode de livraison
    // Flux simplifié: paiement = commande directement en préparation
    List<Map<String, String>> statusOptions;

    if (deliveryMode == 'pickup') {
      // Pour le retrait en boutique
      statusOptions = [
        {'status': 'preparing', 'label': '📦 En préparation'},
        {'status': 'ready_pickup', 'label': '🏪 Prêt pour retrait'},
        {'status': 'arrived', 'label': '🏃 Client arrivé'},
        {'status': 'delivered', 'label': '🤝 Retiré par client'},
        {'status': 'completed', 'label': '✨ Terminé'},
        {'status': 'cancelled', 'label': '❌ Annulé'},
      ];
    } else {
      // Pour la livraison
      statusOptions = [
        {'status': 'preparing', 'label': '📦 En préparation'},
        {'status': 'shipped', 'label': '🚚 En livraison'},
        {'status': 'delivered', 'label': '📬 Livré'},
        {'status': 'completed', 'label': '✨ Terminé'},
        {'status': 'cancelled', 'label': '❌ Annulé'},
      ];
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.edit_note, color: AppTheme.primaryColor),
            const SizedBox(width: 8),
            const Text('Changer le statut'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: statusOptions.map((option) {
            return _buildStatusOption(
              option['status']!,
              option['label']!,
              currentStatus,
              orderId,
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildStatusOption(
    String status,
    String label,
    String currentStatus,
    String orderId,
  ) {
    final isSelected = status == currentStatus;

    return ListTile(
      title: Text(label),
      leading: Radio<String>(
        value: status,
        groupValue: currentStatus,
        onChanged: (value) {
          if (value != null) {
            Navigator.pop(context);
            _updateOrderStatus(orderId, value);
          }
        },
      ),
      tileColor: isSelected ? Colors.blue.shade50 : null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending':
        return AppTheme.primaryColor;
      case 'confirmed':
        return Colors.blue;
      case 'processing':
      case 'preparing':
        return Colors.purple;
      case 'ready_for_pickup':
      case 'ready':
      case 'ready_pickup':
        return Colors.teal;
      case 'arrived':
        return Colors.blue;
      case 'shipped':
        return AppTheme.tertiaryColor;
      case 'delivered':
        return Colors.green;
      case 'completed':
        return AppTheme.statusSuccess;
      case 'cancelled':
        return AppTheme.statusError;
      default:
        return Colors.grey;
    }
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'pending':
        return 'En attente';
      case 'confirmed':
        return 'Confirmé';
      case 'processing':
      case 'preparing':
        return 'En préparation';
      case 'ready_for_pickup':
      case 'ready':
      case 'ready_pickup':
        return 'Prêt pour retrait';
      case 'arrived':
        return 'Client arrivé';
      case 'shipped':
        return 'En livraison';
      case 'delivered':
        return 'Livré/Retiré';
      case 'completed':
        return 'Terminé';
      case 'cancelled':
        return 'Annulé';
      default:
        return status;
    }
  }

  IconData _getPaymentIcon(String method) {
    switch (method) {
      case 'orange_money':
        return Icons.phone_android;
      case 'moov_money':
        return Icons.phone_android;
      case 'sank_money':
        return Icons.phone_android;
      case 'wave':
        return Icons.waves;
      case 'ligdi_cash':
        return Icons.account_balance_wallet;
      case 'telecel_money':
        return Icons.phone_android;
      case 'cash':
        return Icons.money;
      default:
        return Icons.payment;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Commandes Reçues'),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => NavigationHelper.goBack(
            context,
            vendorFallback: '/vendor/dashboard',
          ),
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.filter_list),
            onSelected: (value) {
              setState(() => _selectedStatus = value);
              _loadOrders();
            },
            itemBuilder: (context) => _statusLabels.entries.map((entry) {
              return PopupMenuItem(
                value: entry.key,
                child: Row(
                  children: [
                    if (entry.key == _selectedStatus)
                      const Icon(Icons.check, size: 20)
                    else
                      const SizedBox(width: 20),
                    const SizedBox(width: 8),
                    Text(entry.value),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _orders.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.shopping_bag_outlined,
                    size: 100,
                    color: Colors.grey.shade300,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Aucune commande',
                    style: TextStyle(fontSize: 18, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _selectedStatus == 'all'
                        ? 'Vos commandes apparaîtront ici'
                        : 'Aucune commande avec ce statut',
                    style: TextStyle(color: Colors.grey.shade500),
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: _loadOrders,
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _orders.length,
                itemBuilder: (context, index) {
                  final order = _orders[index];
                  final createdAt = DateTime.parse(order['created_at']);
                  final customer = order['customer'];

                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: InkWell(
                      onTap: () => _showOrderDetail(order),
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Header
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: Colors.blue.shade50,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Icon(
                                        Icons.shopping_bag_outlined,
                                        color: Colors.blue.shade700,
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '#${order['id'].toString().substring(0, 8)}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                          ),
                                        ),
                                        Text(
                                          DateFormat(
                                            'dd/MM/yyyy HH:mm',
                                          ).format(createdAt),
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey.shade600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _getStatusColor(order['status']),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    _getStatusText(order['status']),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 24),

                            // Customer Info
                            Row(
                              children: [
                                Icon(
                                  Icons.person_outline,
                                  size: 18,
                                  color: Colors.grey.shade600,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    customer?['full_name'] ?? 'Client',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Colors.grey.shade700,
                                    ),
                                  ),
                                ),
                                // Badge mode de livraison
                                if (order['delivery_mode'] == 'vendor')
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.blue[100],
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.delivery_dining,
                                          size: 14,
                                          color: Colors.blue[700],
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'À livrer',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.blue[700],
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                else if (order['delivery_mode'] == 'pickup')
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.orange[100],
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.store,
                                          size: 14,
                                          color: Colors.orange[700],
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Retrait',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.orange[700],
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                else if (order['delivery_mode'] ==
                                    'aldi_delivery')
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.green[100],
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.local_shipping,
                                          size: 14,
                                          color: Colors.green[700],
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'AlDi',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.green[700],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),

                            // Payment Method
                            Row(
                              children: [
                                Icon(
                                  _getPaymentIcon(
                                    order['payment_method'] ?? '',
                                  ),
                                  size: 18,
                                  color: Colors.grey.shade600,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  order['payment_method']
                                          ?.replaceAll('_', ' ')
                                          .toUpperCase() ??
                                      'N/A',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Colors.grey.shade700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // Amount
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Montant Total',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  '${order['total_amount']} FCFA',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF6A11CB),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // Actions
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => _showOrderDetail(order),
                                    icon: const Icon(
                                      Icons.visibility,
                                      size: 18,
                                    ),
                                    label: const Text('Détails'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFF6A11CB),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () => _showStatusDialog(
                                      order['id'],
                                      order['status'],
                                    ),
                                    icon: const Icon(Icons.edit, size: 18),
                                    label: const Text('Statut'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF6A11CB),
                                      foregroundColor: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            // Bouton Scanner QR visible quand commande prête pour retrait ou client arrivé
                            if ((order['status'] == 'ready_pickup' ||
                                    order['status'] == 'arrived') &&
                                order['delivery_mode'] == 'pickup') ...[
                              const SizedBox(height: 12),
                              // Badge "Client arrivé" si applicable
                              if (order['status'] == 'arrived') ...[
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                    horizontal: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.shade50,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: Colors.blue.shade200,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.person_pin_circle,
                                        color: Colors.blue.shade700,
                                        size: 24,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '🏃 Le client est arrivé à votre boutique !',
                                          style: TextStyle(
                                            color: Colors.blue.shade800,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  onPressed: () =>
                                      _scanPickupQRCode(order['id']),
                                  icon: const Icon(
                                    Icons.qr_code_scanner,
                                    size: 24,
                                  ),
                                  label: const Text(
                                    '📱 SCANNER LE QR DU CLIENT',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.green,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ),
                            ],

                            // Bouton QR pour livraison AlDi - le vendeur affiche le QR pour que le livreur le scanne
                            if ((order['status'] == 'assigned' ||
                                    order['status'] == 'ready_for_pickup') &&
                                order['delivery_mode'] == 'aldi_delivery') ...[
                              const SizedBox(height: 12),
                              Container(
                                width: double.infinity,
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                  horizontal: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.orange.shade50,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Colors.orange.shade200,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.local_shipping,
                                      color: Colors.orange.shade700,
                                      size: 24,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '🚚 Un livreur AlDi a accepté cette commande',
                                        style: TextStyle(
                                          color: Colors.orange.shade800,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  onPressed: () =>
                                      _showVendorPickupQRCode(order['id']),
                                  icon: const Icon(
                                    Icons.qr_code,
                                    size: 24,
                                  ),
                                  label: const Text(
                                    '📱 AFFICHER LE QR POUR LE LIVREUR',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.orange,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }

  void _showOrderDetail(Map<String, dynamic> order) async {
    try {
      // Load order items
      final orderItems = await _supabase
          .from('order_items')
          .select('*, products(name, image_urls)')
          .eq('order_id', order['id']);

      if (!mounted) return;

      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) => Container(
          height: MediaQuery.of(context).size.height * 0.8,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(20),
                  ),
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Text(
                        'Commande #${order['id'].toString().substring(0, 8)}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _getStatusColor(order['status']),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _getStatusText(order['status']),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Content
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // Customer Info
                    const Text(
                      'Informations Client',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            order['customer']?['full_name'] ?? 'Client',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(order['customer']?['email'] ?? ''),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Delivery Address
                    Row(
                      children: [
                        const Text(
                          'Adresse de Livraison',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Spacer(),
                        if (order['delivery_mode'] != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: order['delivery_mode'] == 'pickup'
                                  ? Colors.orange.withOpacity(0.1)
                                  : Colors.blue.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              order['delivery_mode'] == 'pickup'
                                  ? 'Retrait en boutique'
                                  : order['delivery_mode'] == 'aldi_delivery'
                                  ? 'Livraison AlDi'
                                  : 'Livraison vendeur',
                              style: TextStyle(
                                fontSize: 12,
                                color: order['delivery_mode'] == 'pickup'
                                    ? Colors.orange[700]
                                    : Colors.blue[700],
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.location_on, color: Colors.red),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  order['delivery_address'] ??
                                      'Adresse non spécifiée',
                                  style: const TextStyle(fontSize: 14),
                                ),
                              ),
                            ],
                          ),
                          // Boutons de navigation si coordonnées disponibles et pas pickup
                          if (order['delivery_latitude'] != null &&
                              order['delivery_longitude'] != null &&
                              order['delivery_mode'] != 'pickup') ...[
                            const SizedBox(height: 12),
                            // Message si c'est le vendeur qui livre
                            if (order['delivery_mode'] == 'vendor') ...[
                              Container(
                                padding: const EdgeInsets.all(10),
                                margin: const EdgeInsets.only(bottom: 12),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Colors.blue[50]!,
                                      Colors.blue[100]!,
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.blue[200]!),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.delivery_dining,
                                      size: 20,
                                      color: Colors.blue[700],
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        'Vous devez livrer cette commande au client',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.blue[800],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            // Bouton Navigation In-App
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () {
                                      final lat = order['delivery_latitude'];
                                      final lng = order['delivery_longitude'];
                                      final address =
                                          order['delivery_address'] ?? 'Client';
                                      final customerName =
                                          order['customer']?['full_name'] ??
                                          'Client';

                                      context.push(
                                        '/navigation',
                                        extra: {
                                          'lat': lat is double
                                              ? lat
                                              : double.tryParse(
                                                      lat.toString(),
                                                    ) ??
                                                    0.0,
                                          'lng': lng is double
                                              ? lng
                                              : double.tryParse(
                                                      lng.toString(),
                                                    ) ??
                                                    0.0,
                                          'name': customerName,
                                          'address': address,
                                          'orderId': order['id'],
                                        },
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.navigation,
                                      size: 18,
                                    ),
                                    label: const Text('Naviguer'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppTheme.primaryColor,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                // Bouton Google Maps externe
                                IconButton(
                                  onPressed: () async {
                                    final lat = order['delivery_latitude'];
                                    final lng = order['delivery_longitude'];
                                    final url = Uri.parse(
                                      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving',
                                    );
                                    if (await canLaunchUrl(url)) {
                                      await launchUrl(
                                        url,
                                        mode: LaunchMode.externalApplication,
                                      );
                                    }
                                  },
                                  icon: const Icon(Icons.map_outlined),
                                  style: IconButton.styleFrom(
                                    backgroundColor: Colors.grey[200],
                                    padding: const EdgeInsets.all(12),
                                  ),
                                  tooltip: 'Google Maps',
                                ),
                              ],
                            ),
                            // Bouton appeler le client
                            if (order['customer']?['phone'] != null) ...[
                              const SizedBox(height: 8),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: () async {
                                    final phone = order['customer']['phone'];
                                    final url = Uri.parse('tel:$phone');
                                    if (await canLaunchUrl(url)) {
                                      await launchUrl(url);
                                    }
                                  },
                                  icon: const Icon(Icons.phone, size: 18),
                                  label: Text(
                                    'Appeler ${order['customer']?['full_name'] ?? 'le client'}',
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.green[700],
                                    side: BorderSide(color: Colors.green[300]!),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                          // Message si mode pickup
                          if (order['delivery_mode'] == 'pickup') ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.orange.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.info_outline,
                                    size: 16,
                                    color: Colors.orange[700],
                                  ),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Le client viendra récupérer sa commande en boutique',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.orange,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Order Items
                    const Text(
                      'Articles',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...orderItems.map((item) {
                      final product = item['products'];
                      final imageUrls = product?['image_urls'] as List?;
                      final imageUrl = imageUrls != null && imageUrls.isNotEmpty
                          ? imageUrls[0]
                          : null;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              if (imageUrl != null)
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.network(
                                    imageUrl,
                                    width: 60,
                                    height: 60,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      width: 60,
                                      height: 60,
                                      color: Colors.grey.shade200,
                                      child: const Icon(Icons.image),
                                    ),
                                  ),
                                ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      product?['name'] ?? '',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Quantité: ${item['quantity']}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '${item['price'] * item['quantity']} F',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 24),

                    // Payment Summary
                    const Text(
                      'Résumé',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Sous-total'),
                              Text('${order['total_amount'] - 1000} FCFA'),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Livraison'),
                              Text('1000 FCFA'),
                            ],
                          ),
                          const Divider(height: 24),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Total',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                '${order['total_amount']} FCFA',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                  color: Color(0xFF6A11CB),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Preuve de retrait/livraison pour commandes terminées
                    _buildVendorCompletionProof(order),

                    // Actions rapides selon le statut
                    _buildQuickActions(order),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    }
  }

  Widget _buildVendorCompletionProof(Map<String, dynamic> order) {
    final status = order['status'] as String?;

    // Afficher seulement si la commande est complétée ou livrée
    if (status != 'completed' && status != 'delivered') {
      return const SizedBox.shrink();
    }

    final deliveryMode = order['delivery_mode'] as String? ?? 'delivery';
    final isPickup = deliveryMode == 'pickup';
    final completedAt = order['completed_at'];
    final deliveredAt = order['delivered_at'];
    final pickupVerifiedAt = order['pickup_verified_at'];
    final pickupCode = order['pickup_verification_code'] as String?;
    final deliveryProofPhoto = order['delivery_proof_photo'] as String?;
    final deliveryGpsLat = order['delivery_verified_lat'];
    final deliveryGpsLng = order['delivery_verified_lng'];
    final customerName = order['customer']?['full_name'] ?? 'Client';

    // Parser la date - priorité: pickup_verified_at, delivered_at, completed_at, updated_at
    DateTime? dateTime;
    if (isPickup && pickupVerifiedAt != null) {
      dateTime = DateTime.tryParse(pickupVerifiedAt.toString());
    } else if (deliveredAt != null) {
      dateTime = DateTime.tryParse(deliveredAt.toString());
    } else if (completedAt != null) {
      dateTime = DateTime.tryParse(completedAt.toString());
    } else if (order['updated_at'] != null) {
      dateTime = DateTime.tryParse(order['updated_at'].toString());
    }

    final formattedDate = dateTime != null
        ? '${dateTime.day.toString().padLeft(2, '0')}/${dateTime.month.toString().padLeft(2, '0')}/${dateTime.year}'
        : 'Date inconnue';
    final formattedTime = dateTime != null
        ? '${dateTime.hour.toString().padLeft(2, '0')}h${dateTime.minute.toString().padLeft(2, '0')}'
        : '';

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.green.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // En-tête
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
                      isPickup
                          ? 'Commande retirée par le client'
                          : 'Commande livrée',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Colors.green,
                      ),
                    ),
                    if (status == 'completed')
                      const Text(
                        'Confirmé par le client - Paiement reçu ✓',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      )
                    else
                      const Text(
                        'En attente de confirmation client',
                        style: TextStyle(fontSize: 12, color: Colors.orange),
                      ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 16),

          // Détails
          _buildProofRow(Icons.person, 'Client', customerName),
          const SizedBox(height: 8),
          _buildProofRow(Icons.calendar_today, 'Date', formattedDate),
          const SizedBox(height: 8),
          _buildProofRow(Icons.access_time, 'Heure', formattedTime),

          // Code QR scanné (pour pickup)
          if (isPickup && pickupCode != null) ...[
            const SizedBox(height: 8),
            _buildProofRow(
              Icons.qr_code_scanner,
              'Code scanné',
              pickupCode,
              valueColor: Colors.green,
            ),
          ],

          // Position GPS validée (pour livraison)
          if (!isPickup &&
              deliveryGpsLat != null &&
              deliveryGpsLng != null) ...[
            const SizedBox(height: 8),
            _buildProofRow(
              Icons.gps_fixed,
              'Position GPS',
              'Validée ✓',
              valueColor: Colors.green,
            ),
          ],

          // Photo de preuve
          if (deliveryProofPhoto != null && deliveryProofPhoto.isNotEmpty) ...[
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () {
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
                          deliveryProofPhoto,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Padding(
                            padding: EdgeInsets.all(40),
                            child: Icon(Icons.error, size: 48),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  children: [
                    Icon(Icons.photo_camera, color: Colors.grey[600], size: 20),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Voir la photo de preuve',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      color: Colors.grey[400],
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProofRow(
    IconData icon,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Row(
      children: [
        Icon(icon, size: 16, color: Colors.grey[600]),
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

  Widget _buildQuickActions(Map<String, dynamic> order) {
    final status = order['status'] as String?;
    final deliveryMode =
        order['delivery_mode'] as String? ?? order['delivery_type'] as String?;
    final isPickup = deliveryMode == 'pickup';
    final isVendorDelivery =
        deliveryMode == 'vendor_delivery' || deliveryMode == 'delivery';
    final isAldiDelivery = deliveryMode == 'aldi_delivery';

    // Ne pas afficher les actions si la commande est déjà livrée, complétée ou annulée
    if (status == 'delivered' ||
        status == 'completed' ||
        status == 'cancelled') {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.flash_on, color: Colors.blue.shade700),
              const SizedBox(width: 8),
              Text(
                'Actions rapides',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: Colors.blue.shade700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Bouton pour passer en préparation (commandes en attente ou confirmées)
          if (status == 'pending' || status == 'confirmed' || status == 'paid')
            _buildActionButton(
              label: '👨‍🍳 Mettre en préparation',
              icon: Icons.restaurant,
              color: Colors.orange,
              onPressed: () {
                Navigator.pop(context);
                _updateOrderStatus(order['id'], 'preparing');
              },
            ),

          // Pour le mode pickup
          if (isPickup) ...[
            // Paiement confirmé = commande directement en préparation
            if (status == 'preparing')
              _buildActionButton(
                label: '✅ Commande prête (client peut venir)',
                icon: Icons.store,
                color: Colors.teal,
                onPressed: () {
                  Navigator.pop(context);
                  _updateOrderStatus(order['id'], 'ready_pickup');
                },
              ),
            if (status == 'ready_pickup')
              _buildActionButton(
                label: '📱 Scanner le QR code du client',
                icon: Icons.qr_code_scanner,
                color: Colors.green,
                onPressed: () {
                  Navigator.pop(context);
                  _scanPickupQRCode(order['id']);
                },
              ),
          ],

          // Pour la livraison vendeur
          if (isVendorDelivery) ...[
            // Paiement confirmé = commande directement en préparation
            if (status == 'preparing')
              _buildActionButton(
                label: '🚚 Partir livrer',
                icon: Icons.local_shipping,
                color: Colors.blue,
                onPressed: () async {
                  Navigator.pop(context);
                  await _updateOrderStatus(order['id'], 'shipped');
                  // Ouvrir l'écran de navigation si coordonnées disponibles
                  if (order['delivery_latitude'] != null &&
                      order['delivery_longitude'] != null &&
                      mounted) {
                    final lat = order['delivery_latitude'];
                    final lng = order['delivery_longitude'];
                    final address = order['delivery_address'] ?? 'Client';
                    final customerName =
                        order['customer']?['full_name'] ?? 'Client';

                    context.push(
                      '/navigation',
                      extra: {
                        'lat': lat is double
                            ? lat
                            : double.tryParse(lat.toString()) ?? 0.0,
                        'lng': lng is double
                            ? lng
                            : double.tryParse(lng.toString()) ?? 0.0,
                        'name': customerName,
                        'address': address,
                        'orderId': order['id'],
                      },
                    );
                  }
                },
              ),
            if (status == 'shipped')
              _buildActionButton(
                label: '📱 Afficher mon QR code',
                icon: Icons.qr_code,
                color: Colors.green,
                onPressed: () {
                  Navigator.pop(context);
                  _showDeliveryQRCode(order['id']);
                },
              ),
          ],

          // Pour la livraison AlDi (livreur externe)
          if (isAldiDelivery) ...[
            // Commande en préparation -> Prête pour le livreur
            if (status == 'preparing')
              _buildActionButton(
                label: '✅ Commande prête (livreur peut venir)',
                icon: Icons.local_shipping,
                color: Colors.teal,
                onPressed: () {
                  Navigator.pop(context);
                  _updateOrderStatus(order['id'], 'ready_for_pickup');
                },
              ),
            // Commande prête -> Afficher QR pour le livreur
            if (status == 'ready_for_pickup' || status == 'assigned')
              _buildActionButton(
                label: '📱 QR Code pour le livreur',
                icon: Icons.qr_code,
                color: Colors.green,
                onPressed: () {
                  Navigator.pop(context);
                  _showVendorPickupQRCode(order['id']);
                },
              ),
            // Info si commande en transit
            if (status == 'in_transit' || status == 'picked_up')
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green[200]!),
                ),
                child: Row(
                  children: [
                    Icon(Icons.local_shipping, color: Colors.green[700]),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '🚚 Le livreur est en route vers le client',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: Colors.green[800],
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

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelivery(String orderId) async {
    // Récupérer la commande pour savoir le mode de livraison
    final order = _orders.firstWhere(
      (o) => o['id'] == orderId,
      orElse: () => <String, dynamic>{},
    );

    final deliveryMode =
        order['delivery_mode'] as String? ??
        order['delivery_type'] as String? ??
        'delivery';
    final isPickup = deliveryMode == 'pickup';

    if (isPickup) {
      // Pour le pickup, scanner le QR code du client
      await _scanPickupQRCode(orderId);
    } else {
      // Pour la livraison, vérifier la position GPS
      await _confirmDeliveryWithGPS(orderId, order);
    }
  }

  /// Scanner le QR code du client pour confirmer le retrait
  Future<void> _scanPickupQRCode(String orderId) async {
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _QRCodeScannerDialog(expectedOrderId: orderId),
    );

    if (result == null) return; // Annulé

    // Vérifier le QR code ou le code manuel
    try {
      Map<String, dynamic> verification;

      if (result.startsWith('MANUAL:')) {
        // Code saisi manuellement
        final manualCode = result.substring(7); // Enlever le préfixe "MANUAL:"
        verification =
            await DeliveryVerificationService.verifyPickupByManualCode(
              manualCode: manualCode,
              vendorId: _supabase.auth.currentUser!.id,
            );
      } else {
        // QR code scanné
        verification = await DeliveryVerificationService.verifyPickupQRCode(
          qrData: result,
          vendorId: _supabase.auth.currentUser!.id,
        );
      }

      if (mounted) {
        if (verification['success']) {
          // Afficher un dialogue de succès avec les détails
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
                    'Retrait confirmé !',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Le client a récupéré sa commande.\nIl doit maintenant confirmer la réception pour libérer votre paiement.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.timer, color: Colors.blue, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          'Confirmation auto dans 72h',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.blue[700],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text('Compris'),
                  ),
                ),
              ],
            ),
          );
          _loadOrders();
        } else {
          // Afficher l'erreur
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
        ErrorHandler.showError(context, e);
      }
    }
  }

  /// Afficher le QR code du vendeur pour que le client le scanne (livraison)
  Future<void> _showDeliveryQRCode(String orderId) async {
    try {
      // Générer ou récupérer le QR code
      final result = await DeliveryVerificationService.generateDeliveryQRCode(
        orderId: orderId,
        delivererId: _supabase.auth.currentUser!.id,
      );

      if (!result['success']) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Erreur: ${result['error']}'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      final qrData = result['qrData'] as String;
      final verificationCode = result['code'] as String;

      // Afficher le QR code
      if (mounted) {
        await showDialog(
          context: context,
          builder: (context) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.qr_code,
                      color: Colors.white,
                      size: 32,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Mon QR de livraison',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Le client doit scanner ce code pour confirmer la réception',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey[600], fontSize: 14),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: QrImageView(
                      data: qrData,
                      version: QrVersions.auto,
                      size: 200,
                      backgroundColor: Colors.white,
                      eyeStyle: const QrEyeStyle(
                        eyeShape: QrEyeShape.square,
                        color: Colors.blue,
                      ),
                      dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.grey[100],
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey[300]!),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.vpn_key, size: 18, color: Colors.grey),
                        const SizedBox(width: 8),
                        Text(
                          verificationCode,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Code de secours si le scan échoue',
                    style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text('Fermer'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    }
  }

  /// Afficher le QR code pour que le LIVREUR AlDi le scanne pour confirmer la récupération
  Future<void> _showVendorPickupQRCode(String orderId) async {
    // Utiliser le numéro de commande simplifié
    final orderNumber = orderId.length >= 8 
        ? orderId.substring(0, 8).toUpperCase() 
        : orderId.toUpperCase();
    
    final qrData = DeliveryVerificationService.generateSimpleQRData(orderId);

    // Afficher le QR code avec le numéro de commande
    if (mounted) {
      await showDialog(
        context: context,
        builder: (context) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.orange,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.local_shipping,
                      color: Colors.white,
                      size: 32,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '📦 QR pour le livreur',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Le livreur AlDi doit scanner ce code\nou saisir le numéro de commande',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey[600], fontSize: 14),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.orange, width: 3),
                    ),
                    child: QrImageView(
                      data: qrData['qrData'] as String,
                      version: QrVersions.auto,
                      size: 200,
                      backgroundColor: Colors.white,
                      eyeStyle: const QrEyeStyle(
                        eyeShape: QrEyeShape.square,
                        color: Colors.orange,
                      ),
                      dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  // Numéro de commande bien visible
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 16,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.orange[50],
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.orange[200]!),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'Numéro de commande',
                          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '#$orderNumber',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                            color: Colors.orange[800],
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Le livreur peut saisir ce numéro si le scan échoue',
                    style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                  ),
                  const SizedBox(height: 16),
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
                            'Le client sera notifié dès que le livreur aura confirmé la récupération',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.blue[800],
                            ),
                          ),
                        ),
                      ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(context),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.orange,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text('Fermer'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
  }

  /// Confirmer la livraison avec vérification GPS
  Future<void> _confirmDeliveryWithGPS(
    String orderId,
    Map<String, dynamic> order,
  ) async {
    // Récupérer les coordonnées du client
    final clientLat = order['delivery_latitude'] as double?;
    final clientLng = order['delivery_longitude'] as double?;

    if (clientLat == null || clientLng == null) {
      // Pas de coordonnées, permettre la confirmation manuelle
      await _confirmDeliveryManual(orderId);
      return;
    }

    // Montrer un dialogue de vérification
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.gps_fixed, color: Colors.blue),
            SizedBox(width: 8),
            Text('Vérification GPS'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Column(
                children: [
                  Icon(Icons.location_on, size: 48, color: Colors.blue),
                  SizedBox(height: 12),
                  Text(
                    'Pour confirmer la livraison, vous devez être à moins de 100m du client.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              '🔒 Cette vérification protège vous et le client contre les litiges.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
              textAlign: TextAlign.center,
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
            icon: const Icon(Icons.gps_fixed),
            label: const Text('Vérifier ma position'),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    // Vérifier la proximité
    final verification =
        await DeliveryVerificationService.verifyDeliveryProximity(
          deliveryLat: clientLat,
          deliveryLng: clientLng,
        );

    if (!mounted) return;

    if (verification['success']) {
      // Marquer comme livré
      await _supabase
          .from('orders')
          .update({
            'status': 'delivered',
            'delivered_at': DateTime.now().toIso8601String(),
            'delivery_verified_lat': verification['currentLat'],
            'delivery_verified_lng': verification['currentLng'],
            'delivery_distance_meters': verification['distance'],
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', orderId);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '✅ Livraison confirmée ! Distance: ${verification['distance']}m',
          ),
          backgroundColor: Colors.green,
        ),
      );
      _loadOrders();
    } else {
      // Trop loin, proposer de prendre une photo comme preuve alternative
      final usePhoto = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.warning, color: Colors.orange),
              SizedBox(width: 8),
              Text('Trop loin'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(verification['error'] ?? 'Vous êtes trop loin du client'),
              const SizedBox(height: 16),
              const Text(
                'Vous pouvez prendre une photo comme preuve de livraison si vous avez bien livré.',
                style: TextStyle(fontSize: 13),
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
              icon: const Icon(Icons.camera_alt),
              label: const Text('Prendre une photo'),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            ),
          ],
        ),
      );

      if (usePhoto == true) {
        await _takeDeliveryPhoto(orderId);
      }
    }
  }

  /// Confirmation manuelle (sans GPS)
  Future<void> _confirmDeliveryManual(String orderId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green),
            SizedBox(width: 8),
            Text('Confirmer la livraison'),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Confirmer que le client a bien reçu sa commande ?'),
            SizedBox(height: 12),
            Text(
              '⚠️ Les coordonnées du client ne sont pas disponibles. La vérification GPS n\'est pas possible.',
              style: TextStyle(color: Colors.orange, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    await _updateOrderStatus(orderId, 'delivered');
  }

  /// Prendre une photo de preuve de livraison
  Future<void> _takeDeliveryPhoto(String orderId) async {
    // TODO: Implémenter la prise de photo avec image_picker
    // Pour l'instant, on permet la confirmation manuelle
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          '📷 Fonctionnalité photo bientôt disponible. Confirmation manuelle autorisée.',
        ),
        backgroundColor: Colors.orange,
      ),
    );
    await _confirmDeliveryManual(orderId);
  }
}

/// Dialogue de scan QR code avec option saisie manuelle
class _QRCodeScannerDialog extends StatefulWidget {
  final String expectedOrderId;

  const _QRCodeScannerDialog({required this.expectedOrderId});

  @override
  State<_QRCodeScannerDialog> createState() => _QRCodeScannerDialogState();
}

class _QRCodeScannerDialogState extends State<_QRCodeScannerDialog> {
  final MobileScannerController _controller = MobileScannerController();
  final TextEditingController _manualCodeController = TextEditingController();
  bool _hasScanned = false;
  bool _showManualInput = false;

  @override
  void dispose() {
    _controller.dispose();
    _manualCodeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(
                  _showManualInput ? Icons.keyboard : Icons.qr_code_scanner,
                  color: Colors.green,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _showManualInput
                        ? 'Saisir le code'
                        : 'Scanner le QR du client',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (_showManualInput) ...[
              // Mode saisie manuelle
              TextField(
                controller: _manualCodeController,
                decoration: InputDecoration(
                  labelText: 'Code de retrait',
                  hintText: 'Ex: YK-123456-78901',
                  prefixIcon: const Icon(Icons.vpn_key),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: Colors.grey[100],
                ),
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 16,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 16),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    final code = _manualCodeController.text.trim();
                    if (code.isNotEmpty) {
                      // Retourner le code avec un préfixe spécial pour indiquer saisie manuelle
                      Navigator.pop(context, 'MANUAL:$code');
                    }
                  },
                  icon: const Icon(Icons.check),
                  label: const Text('Valider le code'),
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
            ] else ...[
              // Mode scanner QR
              Container(
                height: 280,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.green, width: 3),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: MobileScanner(
                    controller: _controller,
                    onDetect: (capture) {
                      if (_hasScanned) return;

                      final barcode = capture.barcodes.firstOrNull;
                      if (barcode?.rawValue != null) {
                        _hasScanned = true;
                        Navigator.pop(context, barcode!.rawValue);
                      }
                    },
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Instructions
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline, size: 20, color: Colors.grey),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Demandez au client de vous montrer son QR code de retrait',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Bouton saisie manuelle
              OutlinedButton.icon(
                onPressed: () => setState(() => _showManualInput = true),
                icon: const Icon(Icons.keyboard, size: 18),
                label: const Text('Le scan ne marche pas ? Saisir le code'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.orange,
                  side: const BorderSide(color: Colors.orange),
                ),
              ),
            ],

            const SizedBox(height: 12),

            // Bouton annuler
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler'),
            ),
          ],
        ),
      ),
    );
  }
}
