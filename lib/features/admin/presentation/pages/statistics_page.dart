import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:yiika_app/core/services/supabase_service.dart';
import 'package:intl/intl.dart';

class StatisticsPage extends StatefulWidget {
  final bool embedded;
  
  const StatisticsPage({super.key, this.embedded = false});

  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  final _supabase = SupabaseService.client;
  bool _isLoading = true;
  String _periodFilter = '7days'; // 7days, 30days, 90days, year

  // Stats data
  Map<String, dynamic> _overallStats = {};
  List<Map<String, dynamic>> _revenueData = [];
  List<Map<String, dynamic>> _ordersData = [];
  List<Map<String, dynamic>> _categoryData = [];
  List<Map<String, dynamic>> _paymentMethodData = [];

  @override
  void initState() {
    super.initState();
    _loadStatistics();
  }

  Future<void> _loadStatistics() async {
    setState(() => _isLoading = true);

    try {
      // Load overall stats
      await _loadOverallStats();
      
      // Load chart data based on period
      await _loadRevenueData();
      await _loadOrdersData();
      await _loadCategoryData();
      await _loadPaymentMethodData();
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

  Future<void> _loadOverallStats() async {
    // Total users
    final usersResponse = await _supabase
        .from('users')
        .select();
    final totalUsers = usersResponse.length;

    // Total products
    final productsResponse = await _supabase
        .from('products')
        .select();
    final totalProducts = productsResponse.length;

    // Total orders
    final ordersResponse = await _supabase
        .from('orders')
        .select('id, total_amount');
    final totalOrders = ordersResponse.length;
    
    // Calculate total revenue
    final orders = ordersResponse as List;
    final totalRevenue = orders.fold<double>(
      0,
      (sum, order) => sum + (order['total_amount'] as num).toDouble(),
    );

    // Completed payments
    final paymentsResponse = await _supabase
        .from('payments')
        .select('amount')
        .eq('status', 'completed');
    final completedRevenue = (paymentsResponse as List).fold<double>(
      0,
      (sum, payment) => sum + (payment['amount'] as num).toDouble(),
    );

    setState(() {
      _overallStats = {
        'totalUsers': totalUsers,
        'totalProducts': totalProducts,
        'totalOrders': totalOrders,
        'totalRevenue': totalRevenue,
        'completedRevenue': completedRevenue,
      };
    });
  }

  Future<void> _loadRevenueData() async {
    final daysBack = _getPeriodDays();
    final startDate = DateTime.now().subtract(Duration(days: daysBack));

    final response = await _supabase
        .from('payments')
        .select('amount, created_at')
        .eq('status', 'completed')
        .gte('created_at', startDate.toIso8601String())
        .order('created_at');

    final payments = response as List;
    
    // Group by date
    final Map<String, double> revenueByDate = {};
    for (var payment in payments) {
      final date = DateTime.parse(payment['created_at']);
      final dateKey = DateFormat('dd/MM').format(date);
      revenueByDate[dateKey] = (revenueByDate[dateKey] ?? 0) + (payment['amount'] as num).toDouble();
    }

    setState(() {
      _revenueData = revenueByDate.entries
          .map((e) => {'date': e.key, 'amount': e.value})
          .toList();
    });
  }

  Future<void> _loadOrdersData() async {
    final daysBack = _getPeriodDays();
    final startDate = DateTime.now().subtract(Duration(days: daysBack));

    final response = await _supabase
        .from('orders')
        .select('status, created_at')
        .gte('created_at', startDate.toIso8601String());

    final orders = response as List;
    
    // Group by status
    final Map<String, int> ordersByStatus = {};
    for (var order in orders) {
      final status = order['status'] as String;
      ordersByStatus[status] = (ordersByStatus[status] ?? 0) + 1;
    }

    setState(() {
      _ordersData = ordersByStatus.entries
          .map((e) => {'status': e.key, 'count': e.value})
          .toList();
    });
  }

  Future<void> _loadCategoryData() async {
    final response = await _supabase
        .from('products')
        .select('category')
        .eq('is_active', true);

    final products = response as List;
    
    // Group by category
    final Map<String, int> productsByCategory = {};
    for (var product in products) {
      final category = product['category'] as String;
      productsByCategory[category] = (productsByCategory[category] ?? 0) + 1;
    }

    setState(() {
      _categoryData = productsByCategory.entries
          .map((e) => {'category': e.key, 'count': e.value})
          .toList()
        ..sort((a, b) => (b['count'] as int).compareTo(a['count'] as int));
    });
  }

  Future<void> _loadPaymentMethodData() async {
    final daysBack = _getPeriodDays();
    final startDate = DateTime.now().subtract(Duration(days: daysBack));

    final response = await _supabase
        .from('payments')
        .select('payment_method, amount')
        .eq('status', 'completed')
        .gte('created_at', startDate.toIso8601String());

    final payments = response as List;
    
    // Group by payment method
    final Map<String, double> amountByMethod = {};
    for (var payment in payments) {
      final method = payment['payment_method'] as String;
      amountByMethod[method] = (amountByMethod[method] ?? 0) + (payment['amount'] as num).toDouble();
    }

    setState(() {
      _paymentMethodData = amountByMethod.entries
          .map((e) => {'method': e.key, 'amount': e.value})
          .toList()
        ..sort((a, b) => (b['amount'] as double).compareTo(a['amount'] as double));
    });
  }

  int _getPeriodDays() {
    switch (_periodFilter) {
      case '7days':
        return 7;
      case '30days':
        return 30;
      case '90days':
        return 90;
      case 'year':
        return 365;
      default:
        return 7;
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = _isLoading
        ? const Center(child: CircularProgressIndicator())
        : SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Filter row when embedded
                if (widget.embedded)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Row(
                      children: [
                        Text(
                          'Statistiques',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Spacer(),
                        PopupMenuButton<String>(
                          initialValue: _periodFilter,
                          onSelected: (value) {
                            setState(() => _periodFilter = value);
                            _loadStatistics();
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(value: '7days', child: Text('7 derniers jours')),
                            PopupMenuItem(value: '30days', child: Text('30 derniers jours')),
                            PopupMenuItem(value: '90days', child: Text('90 derniers jours')),
                            PopupMenuItem(value: 'year', child: Text('Cette année')),
                          ],
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.grey.shade300),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_getPeriodLabel()),
                                const SizedBox(width: 4),
                                const Icon(Icons.arrow_drop_down, size: 20),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.refresh),
                          onPressed: _loadStatistics,
                          tooltip: 'Actualiser',
                        ),
                      ],
                    ),
                  ),
                
                // Overall stats cards
                _buildStatsCards(),
                const SizedBox(height: 24),

                // Revenue chart
                _buildChartSection(
                  'Revenus',
                  _buildRevenueChart(),
                ),
                const SizedBox(height: 24),

                // Orders pie chart
                _buildChartSection(
                  'Commandes par statut',
                  _buildOrdersChart(),
                ),
                const SizedBox(height: 24),

                // Category bar chart
                _buildChartSection(
                  'Produits par catégorie',
                  _buildCategoryChart(),
                ),
                const SizedBox(height: 24),

                // Payment methods
                _buildChartSection(
                  'Méthodes de paiement',
                  _buildPaymentMethodChart(),
                ),
              ],
            ),
          );
    
    if (widget.embedded) {
      return body;
    }
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Statistiques'),
        actions: [
          PopupMenuButton<String>(
            initialValue: _periodFilter,
            onSelected: (value) {
              setState(() => _periodFilter = value);
              _loadStatistics();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: '7days', child: Text('7 derniers jours')),
              PopupMenuItem(value: '30days', child: Text('30 derniers jours')),
              PopupMenuItem(value: '90days', child: Text('90 derniers jours')),
              PopupMenuItem(value: 'year', child: Text('Cette année')),
            ],
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Text(_getPeriodLabel()),
                  const Icon(Icons.arrow_drop_down),
                ],
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadStatistics,
            tooltip: 'Actualiser',
          ),
        ],
      ),
      body: body,
    );
  }

  String _getPeriodLabel() {
    switch (_periodFilter) {
      case '7days':
        return '7 jours';
      case '30days':
        return '30 jours';
      case '90days':
        return '90 jours';
      case 'year':
        return 'Année';
      default:
        return '';
    }
  }

  Widget _buildStatsCards() {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      mainAxisSpacing: 16,
      crossAxisSpacing: 16,
      childAspectRatio: 1.5,
      children: [
        _buildStatCard(
          'Utilisateurs',
          '${_overallStats['totalUsers'] ?? 0}',
          Icons.people,
          Colors.blue,
        ),
        _buildStatCard(
          'Produits',
          '${_overallStats['totalProducts'] ?? 0}',
          Icons.inventory_2,
          Colors.purple,
        ),
        _buildStatCard(
          'Commandes',
          '${_overallStats['totalOrders'] ?? 0}',
          Icons.shopping_cart,
          Colors.orange,
        ),
        _buildStatCard(
          'Revenus',
          '${(_overallStats['completedRevenue'] ?? 0).toStringAsFixed(0)} FCFA',
          Icons.attach_money,
          Colors.green,
        ),
      ],
    );
  }

  Widget _buildStatCard(String title, String value, IconData icon, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 24),
                const Spacer(),
              ],
            ),
            const Spacer(),
            Text(
              title,
              style: TextStyle(
                color: Colors.grey[600],
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChartSection(String title, Widget chart) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            chart,
          ],
        ),
      ),
    );
  }

  Widget _buildRevenueChart() {
    if (_revenueData.isEmpty) {
      return const SizedBox(
        height: 200,
        child: Center(child: Text('Aucune donnée disponible')),
      );
    }

    final maxRevenue = _revenueData.fold<double>(
      0,
      (max, data) => (data['amount'] as double) > max ? data['amount'] as double : max,
    );

    return SizedBox(
      height: 300,
      child: LineChart(
        LineChartData(
          gridData: const FlGridData(show: true),
          titlesData: FlTitlesData(
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 60,
                getTitlesWidget: (value, meta) {
                  return Text(
                    '${(value / 1000).toStringAsFixed(0)}k',
                    style: const TextStyle(fontSize: 10),
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 30,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index >= 0 && index < _revenueData.length) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _revenueData[index]['date'],
                        style: const TextStyle(fontSize: 10),
                      ),
                    );
                  }
                  return const Text('');
                },
              ),
            ),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          borderData: FlBorderData(show: true),
          minY: 0,
          maxY: maxRevenue * 1.2,
          lineBarsData: [
            LineChartBarData(
              spots: _revenueData.asMap().entries.map((entry) {
                return FlSpot(
                  entry.key.toDouble(),
                  entry.value['amount'] as double,
                );
              }).toList(),
              isCurved: true,
              color: Colors.green,
              barWidth: 3,
              dotData: const FlDotData(show: true),
              belowBarData: BarAreaData(
                show: true,
                color: Colors.green.withOpacity(0.2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrdersChart() {
    if (_ordersData.isEmpty) {
      return const SizedBox(
        height: 200,
        child: Center(child: Text('Aucune donnée disponible')),
      );
    }

    final total = _ordersData.fold<int>(0, (sum, data) => sum + (data['count'] as int));

    return SizedBox(
      height: 250,
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: PieChart(
              PieChartData(
                sections: _ordersData.asMap().entries.map((entry) {
                  final index = entry.key;
                  final data = entry.value;
                  final count = data['count'] as int;
                  final percentage = (count / total * 100).toStringAsFixed(1);
                  
                  return PieChartSectionData(
                    value: count.toDouble(),
                    title: '$percentage%',
                    color: _getStatusColor(data['status']),
                    radius: 100,
                    titleStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  );
                }).toList(),
                sectionsSpace: 2,
                centerSpaceRadius: 0,
              ),
            ),
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _ordersData.map((data) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: _getStatusColor(data['status']),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _getStatusLabel(data['status']),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChart() {
    if (_categoryData.isEmpty) {
      return const SizedBox(
        height: 200,
        child: Center(child: Text('Aucune donnée disponible')),
      );
    }

    final maxCount = _categoryData.fold<int>(
      0,
      (max, data) => (data['count'] as int) > max ? data['count'] as int : max,
    );

    return SizedBox(
      height: 300,
      child: BarChart(
        BarChartData(
          alignment: BarChartAlignment.spaceAround,
          maxY: maxCount.toDouble() * 1.2,
          titlesData: FlTitlesData(
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                getTitlesWidget: (value, meta) {
                  return Text(
                    value.toInt().toString(),
                    style: const TextStyle(fontSize: 10),
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index >= 0 && index < _categoryData.length) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _getCategoryShortName(_categoryData[index]['category']),
                        style: const TextStyle(fontSize: 10),
                      ),
                    );
                  }
                  return const Text('');
                },
              ),
            ),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          borderData: FlBorderData(show: false),
          barGroups: _categoryData.asMap().entries.map((entry) {
            return BarChartGroupData(
              x: entry.key,
              barRods: [
                BarChartRodData(
                  toY: (entry.value['count'] as int).toDouble(),
                  color: Colors.purple,
                  width: 20,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(6),
                    topRight: Radius.circular(6),
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildPaymentMethodChart() {
    if (_paymentMethodData.isEmpty) {
      return const SizedBox(
        height: 200,
        child: Center(child: Text('Aucune donnée disponible')),
      );
    }

    return Column(
      children: _paymentMethodData.map((data) {
        final total = _paymentMethodData.fold<double>(
          0,
          (sum, d) => sum + (d['amount'] as double),
        );
        final amount = data['amount'] as double;
        final percentage = (amount / total * 100);

        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _getPaymentMethodLabel(data['method']),
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  Text(
                    '${amount.toStringAsFixed(0)} FCFA',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: percentage / 100,
                backgroundColor: Colors.grey[200],
                color: _getPaymentMethodColor(data['method']),
                minHeight: 10,
                borderRadius: BorderRadius.circular(5),
              ),
              const SizedBox(height: 4),
              Text(
                '${percentage.toStringAsFixed(1)}%',
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
            ],
          ),
        );
      }).toList(),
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

  String _getStatusLabel(String status) {
    switch (status) {
      case 'pending':
        return 'En attente';
      case 'processing':
        return 'Préparation';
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

  String _getCategoryShortName(String category) {
    switch (category) {
      case 'electronics':
        return 'Électro';
      case 'fashion':
        return 'Mode';
      case 'food':
        return 'Alim';
      case 'beauty':
        return 'Beauté';
      case 'home':
        return 'Maison';
      case 'sports':
        return 'Sports';
      default:
        return 'Autre';
    }
  }

  String _getPaymentMethodLabel(String method) {
    switch (method) {
      case 'orange_money':
        return 'Orange Money';
      case 'moov_money':
        return 'Moov Money';
      case 'wave':
        return 'Wave';
      case 'telecel_money':
        return 'Telecel Money';
      default:
        return method;
    }
  }

  Color _getPaymentMethodColor(String method) {
    switch (method) {
      case 'orange_money':
        return Colors.orange;
      case 'moov_money':
        return Colors.blue;
      case 'wave':
        return Colors.lightBlue;
      case 'telecel_money':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }
}
