import 'package:flutter/material.dart';
import 'package:yiika_app/core/services/supabase_service.dart';
import 'package:yiika_app/core/services/admin_log_service.dart';
import 'package:yiika_app/features/orders/domain/order_model.dart';
import 'package:yiika_app/core/constants/app_constants.dart';
import 'package:intl/intl.dart';

class OrdersManagementPage extends StatefulWidget {
  const OrdersManagementPage({super.key});

  @override
  State<OrdersManagementPage> createState() => _OrdersManagementPageState();
}

class _OrdersManagementPageState extends State<OrdersManagementPage> {
  final _supabase = SupabaseService.client;
  List<OrderModel> _orders = [];
  List<OrderModel> _filteredOrders = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _statusFilter = 'all';

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  Future<void> _loadOrders() async {
    setState(() => _isLoading = true);

    try {
      final response = await _supabase.from('orders').select('''
        *,
        customer:customer_id(full_name, email, phone),
        items:order_items(
          *,
          product:product_id(name, price, image_urls)
        )
      ''').order('created_at', ascending: false);

      _orders = (response as List).map((json) => OrderModel.fromJson(json)).toList();
      _applyFilters();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _applyFilters() {
    _filteredOrders = _orders.where((order) {
      // Search filter
      if (_searchQuery.isNotEmpty) {
        final searchLower = _searchQuery.toLowerCase();
        final matchesSearch = order.id.toLowerCase().contains(searchLower) ||
            order.customerName?.toLowerCase().contains(searchLower) == true;
        if (!matchesSearch) return false;
      }

      // Status filter
      if (_statusFilter != 'all') {
        if (order.status != _statusFilter) return false;
      }

      return true;
    }).toList();

    setState(() {});
  }

  Future<void> _updateOrderStatus(OrderModel order, String newStatus) async {
    final adminId = _supabase.auth.currentUser?.id;

    try {
      await _supabase.from('orders').update({
        'status': newStatus,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', order.id);

      // Log action
      if (adminId != null) {
        await AdminLogService.logUpdate(
          adminId: adminId,
          targetType: 'order',
          targetId: order.id,
          category: AdminLogService.categoryOrders,
          oldData: {'status': order.status},
          newData: {'status': newStatus},
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Commande #${order.id.substring(0, 8)} mise à jour'),
            backgroundColor: Colors.green,
          ),
        );
      }

      _loadOrders();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    }
  }

  Future<void> _cancelOrder(OrderModel order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Annuler la commande'),
        content: Text(
          'Êtes-vous sûr de vouloir annuler cette commande?\n\n'
          'Commande: #${order.id.substring(0, 8)}\n'
          'Montant: ${order.totalAmount} FCFA',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Non'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Oui, annuler'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    await _updateOrderStatus(order, AppConstants.orderStatusCancelled);
  }

  void _showOrderDetails(OrderModel order) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 700, maxHeight: 800),
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.all(16),
                color: Theme.of(context).primaryColor,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Détails de la commande',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '#${order.id.substring(0, 8).toUpperCase()}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              // Content
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Status badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: _getStatusColor(order.status),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _getStatusLabel(order.status),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Customer info
                      const Text(
                        'Client',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 8),
                      _buildDetailRow('Nom', order.customerName ?? 'N/A'),
                      _buildDetailRow('Email', order.customerEmail ?? 'N/A'),
                      _buildDetailRow('Téléphone', order.customerPhone ?? 'N/A'),

                      const Divider(height: 32),

                      // Delivery info
                      const Text(
                        'Livraison',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 8),
                      _buildDetailRow('Adresse', order.deliveryAddress ?? 'N/A'),
                      _buildDetailRow('Méthode', order.deliveryMethod),

                      const Divider(height: 32),

                      // Order items
                      const Text(
                        'Articles',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 8),
                      ...order.items.map((item) => Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              title: Text(item.productName),
                              subtitle: Text('Quantité: ${item.quantity}'),
                              trailing: Text(
                                '${item.unitPrice * item.quantity} FCFA',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          )),

                      const Divider(height: 32),

                      // Payment summary
                      const Text(
                        'Paiement',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 8),
                      _buildDetailRow('Sous-total', '${order.subtotal} FCFA'),
                      _buildDetailRow('Livraison', '${order.deliveryFee} FCFA'),
                      _buildDetailRow(
                        'TOTAL',
                        '${order.totalAmount} FCFA',
                        isBold: true,
                      ),
                      _buildDetailRow('Méthode', order.paymentMethod),

                      const Divider(height: 32),

                      // Dates
                      _buildDetailRow(
                        'Commande passée',
                        DateFormat('dd/MM/yyyy à HH:mm').format(order.createdAt.toLocal()),
                      ),
                      if (order.deliveredAt != null)
                        _buildDetailRow(
                          'Livrée le',
                          DateFormat('dd/MM/yyyy à HH:mm').format(order.deliveredAt!.toLocal()),
                        ),
                    ],
                  ),
                ),
              ),

              // Actions
              if (order.status != AppConstants.orderStatusDelivered &&
                  order.status != AppConstants.orderStatusCancelled)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    border: Border(top: BorderSide(color: Colors.grey[300]!)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            _showStatusUpdateDialog(order);
                          },
                          icon: const Icon(Icons.update),
                          label: const Text('Changer statut'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            _cancelOrder(order);
                          },
                          icon: const Icon(Icons.cancel),
                          label: const Text('Annuler'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showStatusUpdateDialog(OrderModel order) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Changer le statut'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('En préparation'),
              leading: const Icon(Icons.shopping_bag, color: Colors.blue),
              onTap: () {
                Navigator.pop(context);
                _updateOrderStatus(order, AppConstants.orderStatusProcessing);
              },
            ),
            ListTile(
              title: const Text('Expédié'),
              leading: const Icon(Icons.local_shipping, color: Colors.orange),
              onTap: () {
                Navigator.pop(context);
                _updateOrderStatus(order, AppConstants.orderStatusShipped);
              },
            ),
            ListTile(
              title: const Text('Livré'),
              leading: const Icon(Icons.check_circle, color: Colors.green),
              onTap: () {
                Navigator.pop(context);
                _updateOrderStatus(order, AppConstants.orderStatusDelivered);
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: TextStyle(
                fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontWeight: isBold ? FontWeight.bold : FontWeight.normal),
            ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case AppConstants.orderStatusPending:
        return Colors.orange;
      case AppConstants.orderStatusProcessing:
        return Colors.blue;
      case AppConstants.orderStatusShipped:
        return Colors.purple;
      case AppConstants.orderStatusDelivered:
        return Colors.green;
      case AppConstants.orderStatusCancelled:
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _getStatusLabel(String status) {
    switch (status) {
      case AppConstants.orderStatusPending:
        return 'EN ATTENTE';
      case AppConstants.orderStatusProcessing:
        return 'EN PRÉPARATION';
      case AppConstants.orderStatusShipped:
        return 'EXPÉDIÉ';
      case AppConstants.orderStatusDelivered:
        return 'LIVRÉ';
      case AppConstants.orderStatusCancelled:
        return 'ANNULÉ';
      default:
        return status.toUpperCase();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestion des Commandes'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadOrders,
            tooltip: 'Actualiser',
          ),
        ],
      ),
      body: Column(
        children: [
          // Search and filters
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.grey[100],
            child: Column(
              children: [
                TextField(
                  decoration: InputDecoration(
                    hintText: 'Rechercher par numéro ou client...',
                    prefixIcon: const Icon(Icons.search),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                  onChanged: (value) {
                    _searchQuery = value;
                    _applyFilters();
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _statusFilter,
                  decoration: InputDecoration(
                    labelText: 'Statut',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('Tous')),
                    DropdownMenuItem(value: 'pending', child: Text('En attente')),
                    DropdownMenuItem(value: 'processing', child: Text('En préparation')),
                    DropdownMenuItem(value: 'shipped', child: Text('Expédié')),
                    DropdownMenuItem(value: 'delivered', child: Text('Livré')),
                    DropdownMenuItem(value: 'cancelled', child: Text('Annulé')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      _statusFilter = value;
                      _applyFilters();
                    }
                  },
                ),
              ],
            ),
          ),

          // Results count
          Container(
            padding: const EdgeInsets.all(12),
            color: Colors.blue[50],
            child: Row(
              children: [
                const Icon(Icons.info_outline, size: 20, color: Colors.blue),
                const SizedBox(width: 8),
                Text(
                  '${_filteredOrders.length} commande(s) trouvée(s)',
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),

          // Orders list
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _filteredOrders.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.shopping_cart_outlined, size: 64, color: Colors.grey[400]),
                            const SizedBox(height: 16),
                            Text(
                              'Aucune commande trouvée',
                              style: TextStyle(color: Colors.grey[600], fontSize: 16),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _filteredOrders.length,
                        itemBuilder: (context, index) {
                          final order = _filteredOrders[index];
                          return _buildOrderCard(order);
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrderCard(OrderModel order) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => _showOrderDetails(order),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '#${order.id.substring(0, 8).toUpperCase()}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          order.customerName ?? 'Client inconnu',
                          style: TextStyle(color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _getStatusColor(order.status),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _getStatusLabel(order.status),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.shopping_bag, size: 16, color: Colors.grey),
                      const SizedBox(width: 4),
                      Text(
                        '${order.items.length} article(s)',
                        style: TextStyle(color: Colors.grey[600], fontSize: 14),
                      ),
                    ],
                  ),
                  Text(
                    '${order.totalAmount} FCFA',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Theme.of(context).primaryColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.calendar_today, size: 16, color: Colors.grey),
                  const SizedBox(width: 4),
                  Text(
                    DateFormat('dd/MM/yyyy à HH:mm').format(order.createdAt.toLocal()),
                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
