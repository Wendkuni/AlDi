import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/app_theme.dart';
import 'paginated_list_view.dart';
import 'lazy_image.dart';

/// Widget de liste de commandes avec pagination et lazy loading
class LazyOrdersList extends StatelessWidget {
  final String? userId;
  final String? vendorId;
  final String? status;
  final Widget Function(BuildContext, Map<String, dynamic>, int)? itemBuilder;
  final Widget? emptyWidget;
  final bool enablePullToRefresh;

  const LazyOrdersList({
    super.key,
    this.userId,
    this.vendorId,
    this.status,
    this.itemBuilder,
    this.emptyWidget,
    this.enablePullToRefresh = true,
  });

  @override
  Widget build(BuildContext context) {
    return PaginatedListView<Map<String, dynamic>>(
      fetchData: _fetchOrders,
      itemBuilder: itemBuilder ?? _defaultItemBuilder,
      pageSize: 15,
      enablePullToRefresh: enablePullToRefresh,
      padding: const EdgeInsets.all(16),
      itemSpacing: 12,
      emptyWidget: emptyWidget ?? _buildEmptyWidget(),
    );
  }

  Future<List<Map<String, dynamic>>> _fetchOrders(int offset, int limit) async {
    final supabase = Supabase.instance.client;
    
    var query = supabase
        .from('orders')
        .select('''
          id,
          status,
          total_amount,
          delivery_fee,
          delivery_mode,
          delivery_address,
          customer_name,
          created_at,
          updated_at
        ''');

    // Filtres
    if (userId != null) {
      query = query.eq('customer_id', userId!);
    }
    if (vendorId != null) {
      query = query.eq('vendor_id', vendorId!);
    }
    if (status != null && status != 'all') {
      if (status == 'active') {
        query = query.inFilter('status', [
          'pending', 'confirmed', 'preparing', 'ready', 'ready_for_pickup',
          'shipped', 'in_transit', 'arrived', 'delivered'
        ]);
      } else {
        query = query.eq('status', status!);
      }
    }

    // Pagination et tri
    final response = await query
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);

    return List<Map<String, dynamic>>.from(response as List);
  }

  Widget _defaultItemBuilder(
    BuildContext context,
    Map<String, dynamic> order,
    int index,
  ) {
    return LazyOrderCard(order: order);
  }

  Widget _buildEmptyWidget() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.receipt_long_outlined, size: 64, color: Colors.grey[300]),
            const SizedBox(height: 16),
            Text(
              'Aucune commande',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Vos commandes apparaîtront ici',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[400],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Carte de commande optimisée
class LazyOrderCard extends StatelessWidget {
  final Map<String, dynamic> order;
  final VoidCallback? onTap;

  const LazyOrderCard({
    super.key,
    required this.order,
    this.onTap,
  });

  String get _orderNumber {
    final number = order['order_number'] ?? order['id'];
    if (number is String && number.length >= 8) {
      return '#${number.substring(0, 8).toUpperCase()}';
    }
    return '#$number';
  }

  String get _status => order['status']?.toString() ?? 'pending';

  double get _totalAmount {
    final total = order['total_amount'];
    if (total is num) return total.toDouble();
    return 0;
  }

  String get _formattedDate {
    final createdAt = order['created_at'];
    if (createdAt == null) return '';
    
    final date = DateTime.parse(createdAt);
    final now = DateTime.now();
    final diff = now.difference(date);

    if (diff.inMinutes < 60) {
      return 'Il y a ${diff.inMinutes} min';
    } else if (diff.inHours < 24) {
      return 'Il y a ${diff.inHours}h';
    } else if (diff.inDays < 7) {
      return 'Il y a ${diff.inDays} jours';
    } else {
      return '${date.day}/${date.month}/${date.year}';
    }
  }

  Color get _statusColor {
    switch (_status) {
      case 'pending':
        return Colors.orange;
      case 'confirmed':
        return Colors.blue;
      case 'preparing':
      case 'ready':
      case 'ready_for_pickup':
        return Colors.purple;
      case 'shipped':
      case 'in_transit':
        return AppTheme.primaryColor;
      case 'arrived':
      case 'delivered':
        return Colors.green;
      case 'completed':
        return Colors.green;
      case 'cancelled':
      case 'refunded':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String get _statusText {
    switch (_status) {
      case 'pending':
        return 'En attente';
      case 'confirmed':
        return 'Confirmée';
      case 'preparing':
        return 'En préparation';
      case 'ready':
      case 'ready_for_pickup':
        return 'Prête';
      case 'shipped':
        return 'Expédiée';
      case 'in_transit':
        return 'En livraison';
      case 'arrived':
        return 'Arrivée';
      case 'delivered':
        return 'Livrée';
      case 'completed':
        return 'Terminée';
      case 'cancelled':
        return 'Annulée';
      case 'refunded':
        return 'Remboursée';
      default:
        return _status;
    }
  }

  IconData get _statusIcon {
    switch (_status) {
      case 'pending':
        return Icons.schedule;
      case 'confirmed':
        return Icons.check_circle_outline;
      case 'preparing':
        return Icons.restaurant;
      case 'ready':
      case 'ready_for_pickup':
        return Icons.inventory_2;
      case 'shipped':
      case 'in_transit':
        return Icons.local_shipping;
      case 'arrived':
      case 'delivered':
        return Icons.location_on;
      case 'completed':
        return Icons.check_circle;
      case 'cancelled':
        return Icons.cancel;
      case 'refunded':
        return Icons.replay;
      default:
        return Icons.receipt;
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: Numéro + Date
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _orderNumber,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                Text(
                  _formattedDate,
                  style: TextStyle(
                    color: Colors.grey[500],
                    fontSize: 12,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Adresse de livraison (si disponible)
            if (order['delivery_address'] != null) ...[
              Row(
                children: [
                  Icon(Icons.location_on_outlined, size: 16, color: Colors.grey[500]),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      order['delivery_address'].toString(),
                      style: TextStyle(
                        color: Colors.grey[600],
                        fontSize: 13,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],

            // Footer: Statut + Montant
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Badge statut
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _statusColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_statusIcon, size: 14, color: _statusColor),
                      const SizedBox(width: 4),
                      Text(
                        _statusText,
                        style: TextStyle(
                          color: _statusColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),

                // Montant total
                Text(
                  '${_totalAmount.toStringAsFixed(0)} F',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton de chargement pour les cartes de commande
class OrderCardSkeleton extends StatelessWidget {
  const OrderCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildSkeletonLine(width: 100, height: 16),
              _buildSkeletonLine(width: 60, height: 12),
            ],
          ),
          const SizedBox(height: 16),
          _buildSkeletonLine(width: double.infinity, height: 14),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildSkeletonLine(width: 80, height: 24),
              _buildSkeletonLine(width: 70, height: 18),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSkeletonLine({required double width, required double height}) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.grey[200],
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }
}
