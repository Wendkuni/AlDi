import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/error_handler.dart';

class VendorDashboardScreen extends StatefulWidget {
  const VendorDashboardScreen({super.key});

  @override
  State<VendorDashboardScreen> createState() => _VendorDashboardScreenState();
}

class _VendorDashboardScreenState extends State<VendorDashboardScreen> {
  final _supabase = Supabase.instance.client;
  bool _isLoading = true;

  Map<String, dynamic> _stats = {
    'totalSales': 0.0,
    'totalOrders': 0,
    'totalProducts': 0,
    'pendingOrders': 0,
    'unreadMessages': 0,
    'todaySales': 0.0,
    'monthSales': 0.0,
  };

  List<Map<String, dynamic>> _recentOrders = [];
  List<Map<String, dynamic>> _topProducts = [];
  List<Map<String, dynamic>> _salesData = [];
  RealtimeChannel? _ordersChannel;

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
    _setupRealtimeListeners();
  }

  @override
  void dispose() {
    _ordersChannel?.unsubscribe();
    super.dispose();
  }

  void _setupRealtimeListeners() {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    // Écouter les changements sur les commandes pour mettre à jour les stats
    _ordersChannel = _supabase
        .channel('vendor_dashboard_orders')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'orders',
          callback: (payload) {
            // Recharger les données quand une commande est modifiée/annulée
            debugPrint('📊 Ordre modifié, rechargement du dashboard...');
            _loadDashboardData();
          },
        )
        .subscribe();
  }

  Future<void> _loadDashboardData() async {
    setState(() => _isLoading = true);

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('Non authentifié');

      // Load statistics
      await Future.wait([
        _loadStats(userId),
        _loadRecentOrders(userId),
        _loadTopProducts(userId),
        _loadSalesData(userId),
        _loadUnreadMessages(userId),
      ]);
    } catch (e) {
      debugPrint('Error loading dashboard: $e');
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadStats(String vendorId) async {
    try {
      // Récupérer les produits du vendeur
      final vendorProducts = await _supabase
          .from('products')
          .select('id')
          .eq('vendor_id', vendorId);

      final totalProducts = (vendorProducts as List).length;

      // Récupérer TOUTES les commandes du vendeur directement via vendor_id
      final ordersData = await _supabase
          .from('orders')
          .select('id, total_amount, created_at, status')
          .eq('vendor_id', vendorId);

      // Statuts de commandes valides pour les statistiques de ventes
      const validStatusesForSales = [
        'confirmed',
        'preparing',
        'ready_pickup',
        'ready_for_pickup',
        'shipped',
        'delivered',
        'completed',
      ];
      const excludedStatuses = ['cancelled', 'refunded', 'expired'];

      // Filtrer les commandes non annulées pour le comptage
      final allOrders = ordersData as List;
      final validOrders = allOrders
          .where((order) => !excludedStatuses.contains(order['status']))
          .toList();

      final totalOrders = validOrders.length;

      // Calculer les ventes totales (commandes validées uniquement)
      double totalSales = 0.0;
      for (var order in validOrders) {
        if (validStatusesForSales.contains(order['status'])) {
          totalSales += (order['total_amount'] ?? 0).toDouble();
        }
      }

      // Commandes en attente (pending + confirmed)
      final pendingOrders = validOrders
          .where(
            (order) =>
                order['status'] == 'pending' || order['status'] == 'confirmed',
          )
          .length;

      // Today's sales
      final today = DateTime.now();
      final todayStart = DateTime(today.year, today.month, today.day);
      double todaySales = 0.0;
      for (var order in validOrders) {
        final createdAt = DateTime.parse(order['created_at']);
        if (createdAt.isAfter(todayStart) &&
            validStatusesForSales.contains(order['status'])) {
          todaySales += (order['total_amount'] ?? 0).toDouble();
        }
      }

      // Month's sales
      final monthStart = DateTime(today.year, today.month, 1);
      double monthSales = 0.0;
      for (var order in validOrders) {
        final createdAt = DateTime.parse(order['created_at']);
        if (createdAt.isAfter(monthStart) &&
            validStatusesForSales.contains(order['status'])) {
          monthSales += (order['total_amount'] ?? 0).toDouble();
        }
      }

      setState(() {
        _stats = {
          ..._stats,
          'totalSales': totalSales,
          'totalOrders': totalOrders,
          'totalProducts': totalProducts,
          'pendingOrders': pendingOrders,
          'todaySales': todaySales,
          'monthSales': monthSales,
        };
      });
    } catch (e) {
      debugPrint('Erreur chargement stats: $e');
      // En cas d'erreur, garder les valeurs par défaut
    }
  }

  Future<void> _loadRecentOrders(String vendorId) async {
    try {
      // Récupérer les commandes récentes directement via vendor_id
      final excludedStatuses = ['cancelled', 'refunded', 'expired'];

      final allOrders = await _supabase
          .from('orders')
          .select('*')
          .eq('vendor_id', vendorId)
          .order('created_at', ascending: false)
          .limit(10);

      // Filtrer côté client les commandes annulées
      final filteredOrders = (allOrders as List)
          .where((order) => !excludedStatuses.contains(order['status']))
          .take(5)
          .toList();

      // Récupérer les infos client pour chaque commande
      final List<Map<String, dynamic>> ordersWithCustomers = [];

      // Collecter tous les customer_ids uniques
      final customerIds = filteredOrders
          .map((order) => order['customer_id'] ?? order['user_id'])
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

      for (var order in filteredOrders) {
        final customerId = order['customer_id'] ?? order['user_id'];
        ordersWithCustomers.add({
          ...order,
          'customer': customersMap[customerId],
        });
      }

      setState(() {
        _recentOrders = ordersWithCustomers;
      });
    } catch (e) {
      debugPrint('Erreur chargement commandes récentes: $e');
      setState(() {
        _recentOrders = [];
      });
    }
  }

  Future<void> _loadTopProducts(String vendorId) async {
    try {
      // Récupérer les produits les plus vendus via une requête simple
      final data = await _supabase
          .from('products')
          .select('id, name, price, image_urls, stock_quantity')
          .eq('vendor_id', vendorId)
          .order('view_count', ascending: false)
          .limit(5);

      setState(() {
        _topProducts = List<Map<String, dynamic>>.from(data);
      });
    } catch (e) {
      debugPrint('Erreur chargement top products: $e');
      setState(() {
        _topProducts = [];
      });
    }
  }

  Future<void> _loadUnreadMessages(String vendorId) async {
    try {
      // Récupérer les conversations du vendeur
      final conversations = await _supabase
          .from('conversations')
          .select('id')
          .or('user1_id.eq.$vendorId,user2_id.eq.$vendorId');

      if (conversations.isEmpty) {
        setState(() {
          _stats['unreadMessages'] = 0;
        });
        return;
      }

      final conversationIds = (conversations as List)
          .map((c) => c['id'])
          .toList();

      // Compter les messages non lus
      final unreadResponse = await _supabase
          .from('messages')
          .select('id')
          .inFilter('conversation_id', conversationIds)
          .neq('sender_id', vendorId)
          .eq('is_read', false);

      setState(() {
        _stats['unreadMessages'] = (unreadResponse as List).length;
      });
    } catch (e) {
      debugPrint('Erreur chargement messages non lus: $e');
      setState(() {
        _stats['unreadMessages'] = 0;
      });
    }
  }

  Future<void> _loadSalesData(String vendorId) async {
    try {
      final now = DateTime.now();
      final last7Days = now.subtract(const Duration(days: 6));

      // Statuts valides pour les ventes
      const validStatusesForSales = [
        'confirmed',
        'preparing',
        'ready_pickup',
        'ready_for_pickup',
        'shipped',
        'delivered',
        'completed',
      ];

      // Initialiser les 7 jours
      final Map<String, double> dailySales = {};
      for (var i = 0; i < 7; i++) {
        final day = last7Days.add(Duration(days: i));
        final dayStr = DateFormat('yyyy-MM-dd').format(day);
        dailySales[dayStr] = 0.0;
      }

      // Récupérer les commandes des 7 derniers jours directement via vendor_id
      final orders = await _supabase
          .from('orders')
          .select('id, created_at, status, total_amount')
          .eq('vendor_id', vendorId)
          .gte('created_at', last7Days.toIso8601String());

      // Calculer les ventes par jour
      for (var order in orders) {
        if (validStatusesForSales.contains(order['status'])) {
          final date = DateTime.parse(order['created_at']);
          final dateStr = DateFormat('yyyy-MM-dd').format(date);
          if (dailySales.containsKey(dateStr)) {
            dailySales[dateStr] =
                (dailySales[dateStr] ?? 0) +
                (order['total_amount'] ?? 0).toDouble();
          }
        }
      }

      setState(() {
        _salesData = dailySales.entries
            .map((e) => {'date': e.key, 'amount': e.value})
            .toList();
      });
    } catch (e) {
      debugPrint('Erreur chargement données ventes: $e');
    }
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.15),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              Icon(Icons.trending_up, color: Colors.green.shade400, size: 16),
            ],
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.grey.shade800,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade600,
              fontWeight: FontWeight.w500,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionCard() {
    return InkWell(
      onTap: () => context.push('/vendor/flash-sales'),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFFF6B35), Color(0xFFFF8E53)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.orange.withOpacity(0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.flash_on, color: Colors.white, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ventes Flash',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Créez des offres limitées pour booster vos ventes',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.9),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 18),
          ],
        ),
      ),
    );
  }

  /// Bouton d'action compact pour la ligne d'actions rapides
  Widget _buildCompactActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [color, color.withOpacity(0.8)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.3),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 28),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShopsCard() {
    return InkWell(
      onTap: () => context.push('/vendor/shops'),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF2196F3), Color(0xFF64B5F6)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.blue.withOpacity(0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.store, color: Colors.white, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Mes Boutiques',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Gérez vos boutiques et personnalisez-les',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.9),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildGoLiveCard() {
    return InkWell(
      onTap: () => context.push('/vendor/live'),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFE53935), Color(0xFFFF5252)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.red.withOpacity(0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.live_tv, color: Colors.white, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Go Live',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Lancez un live pour présenter vos produits',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.9),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildSalesChart() {
    if (_salesData.isEmpty) {
      return const Center(child: Text('Aucune donnée disponible'));
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ventes des 7 derniers jours',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 200,
            child: LineChart(
              LineChartData(
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 1000,
                  getDrawingHorizontalLine: (value) {
                    return FlLine(color: Colors.grey.shade200, strokeWidth: 1);
                  },
                ),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 60,
                      getTitlesWidget: (value, meta) {
                        return Text(
                          '${value.toInt()} F',
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 10,
                          ),
                        );
                      },
                    ),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, meta) {
                        if (value.toInt() >= 0 &&
                            value.toInt() < _salesData.length) {
                          final date = DateTime.parse(
                            _salesData[value.toInt()]['date'],
                          );
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              DateFormat('dd/MM').format(date),
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 10,
                              ),
                            ),
                          );
                        }
                        return const Text('');
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  LineChartBarData(
                    spots: _salesData.asMap().entries.map((entry) {
                      return FlSpot(
                        entry.key.toDouble(),
                        (entry.value['amount'] as num).toDouble(),
                      );
                    }).toList(),
                    isCurved: true,
                    color: AppTheme.primaryColor,
                    barWidth: 3,
                    isStrokeCapRound: true,
                    dotData: const FlDotData(show: true),
                    belowBarData: BarAreaData(
                      show: true,
                      color: AppTheme.primaryColor.withOpacity(0.1),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentOrders() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Commandes Récentes',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              TextButton(
                onPressed: () => context.go('/vendor/orders'),
                child: const Text('Voir tout'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_recentOrders.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('Aucune commande')),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _recentOrders.length,
              separatorBuilder: (_, __) => const Divider(height: 24),
              itemBuilder: (context, index) {
                final order = _recentOrders[index];
                final createdAt = DateTime.parse(order['created_at']);

                return InkWell(
                  onTap: () => context.push('/order/${order['id']}'),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.shopping_bag_outlined,
                          color: Colors.blue.shade700,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              order['customer']?['full_name'] ?? 'Client',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              DateFormat('dd/MM/yyyy HH:mm').format(createdAt),
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${order['total_amount']} FCFA',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _getStatusColor(order['status']),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _getStatusText(order['status']),
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending':
        return Colors.orange;
      case 'processing':
        return Colors.blue;
      case 'shipped':
        return Colors.purple;
      case 'delivered':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'pending':
        return 'En attente';
      case 'processing':
        return 'En cours';
      case 'shipped':
        return 'Expédié';
      case 'delivered':
        return 'Livré';
      case 'cancelled':
        return 'Annulé';
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tableau de Bord'),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadDashboardData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadDashboardData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Stats Grid
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.35,
                    children: [
                      _buildStatCard(
                        title: 'Ventes Totales',
                        value: '${_stats['totalSales']!.toStringAsFixed(0)} F',
                        icon: Icons.attach_money,
                        color: Colors.green,
                      ),
                      _buildStatCard(
                        title: 'Commandes',
                        value: '${_stats['totalOrders']}',
                        icon: Icons.shopping_cart,
                        color: Colors.blue,
                      ),
                      _buildStatCard(
                        title: 'Produits',
                        value: '${_stats['totalProducts']}',
                        icon: Icons.inventory_2,
                        color: Colors.orange,
                      ),
                      _buildStatCard(
                        title: 'Messages',
                        value: '${_stats['unreadMessages']}',
                        icon: Icons.message,
                        color: Colors.purple,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Actions rapides sur une ligne
                  Row(
                    children: [
                      Expanded(
                        child: _buildCompactActionButton(
                          icon: Icons.store,
                          label: 'Boutique',
                          color: const Color(0xFF2196F3),
                          onTap: () => context.push('/vendor/shops'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildCompactActionButton(
                          icon: Icons.live_tv,
                          label: 'Go Live',
                          color: const Color(0xFFE53935),
                          onTap: () => context.push('/vendor/live'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildCompactActionButton(
                          icon: Icons.flash_on,
                          label: 'Flash',
                          color: const Color(0xFFFF6B35),
                          onTap: () => context.push('/vendor/flash-sales'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildCompactActionButton(
                          icon: Icons.group,
                          label: 'Groupés',
                          color: const Color(0xFF4CAF50),
                          onTap: () => context.push('/vendor/group-purchases'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Sales Chart
                  _buildSalesChart(),
                  const SizedBox(height: 24),

                  // Recent Orders
                  _buildRecentOrders(),
                  const SizedBox(height: 16),
                ],
              ),
            ),
    );
  }
}
