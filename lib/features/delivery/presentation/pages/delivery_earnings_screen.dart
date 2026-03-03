import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';

class DeliveryEarningsScreen extends StatefulWidget {
  final bool showBottomNav;
  
  const DeliveryEarningsScreen({super.key, this.showBottomNav = true});

  @override
  State<DeliveryEarningsScreen> createState() => _DeliveryEarningsScreenState();
}

class _DeliveryEarningsScreenState extends State<DeliveryEarningsScreen> {
  final _supabase = Supabase.instance.client;
  
  bool _isLoading = true;
  Map<String, dynamic> _stats = {
    'today': 0.0,
    'week': 0.0,
    'month': 0.0,
    'total': 0.0,
    'todayCount': 0,
    'weekCount': 0,
    'monthCount': 0,
    'totalCount': 0,
  };
  List<Map<String, dynamic>> _recentEarnings = [];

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
          .select('status')
          .eq('user_id', user.id)
          .maybeSingle();

      if (profile == null || profile['status'] != 'active') {
        if (mounted) context.go('/delivery/pending');
        return;
      }

      _loadEarnings();
    } catch (e) {
      if (mounted) context.go('/delivery/pending');
    }
  }

  Future<void> _loadEarnings() async {
    setState(() => _isLoading = true);
    
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      // Charger le profil livreur
      final profile = await _supabase
          .from('delivery_persons')
          .select('id, total_earnings, total_deliveries')
          .eq('user_id', user.id)
          .single();

      // Dates pour les filtres
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);
      final weekStart = todayStart.subtract(Duration(days: now.weekday - 1));
      final monthStart = DateTime(now.year, now.month, 1);
      
      // Charger toutes les livraisons terminées
      final deliveries = await _supabase
          .from('delivery_assignments')
          .select('delivery_fee, delivered_at, created_at')
          .eq('delivery_person_id', profile['id'])
          .eq('status', 'delivered')
          .order('delivered_at', ascending: false)
          .limit(100);

      double todayEarnings = 0;
      double weekEarnings = 0;
      double monthEarnings = 0;
      int todayCount = 0;
      int weekCount = 0;
      int monthCount = 0;

      for (var delivery in deliveries) {
        final completedAt = DateTime.tryParse(delivery['delivered_at'] ?? delivery['created_at'] ?? '');
        if (completedAt == null) continue;
        
        final fee = (delivery['delivery_fee'] ?? 0) * 0.8; // 80% pour le livreur
        
        if (completedAt.isAfter(todayStart)) {
          todayEarnings += fee;
          todayCount++;
        }
        if (completedAt.isAfter(weekStart)) {
          weekEarnings += fee;
          weekCount++;
        }
        if (completedAt.isAfter(monthStart)) {
          monthEarnings += fee;
          monthCount++;
        }
      }

      _stats = {
        'today': todayEarnings,
        'week': weekEarnings,
        'month': monthEarnings,
        'total': (profile['total_earnings'] ?? 0).toDouble(),
        'todayCount': todayCount,
        'weekCount': weekCount,
        'monthCount': monthCount,
        'totalCount': profile['total_deliveries'] ?? 0,
      };

      // Préparer les gains récents groupés par jour
      _recentEarnings = deliveries.take(20).map((d) => Map<String, dynamic>.from(d)).toList();

    } catch (e) {
      debugPrint('Erreur chargement gains: $e');
    }
    
    setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes Gains'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadEarnings,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadEarnings,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Carte principale - Gains du jour
                    _buildMainEarningsCard(),
                    const SizedBox(height: 20),
                    
                    // Statistiques
                    _buildStatsRow(),
                    const SizedBox(height: 24),
                    
                    // Détail des périodes
                    const Text(
                      'Résumé des gains',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildPeriodCards(),
                    const SizedBox(height: 24),
                    
                    // Gains récents
                    const Text(
                      'Dernières livraisons',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildRecentEarningsList(),
                    const SizedBox(height: 24),
                    
                    // Info paiement
                    _buildPaymentInfo(),
                  ],
                ),
              ),
            ),
      bottomNavigationBar: widget.showBottomNav ? _buildBottomNav() : null,
    );
  }

  Widget _buildMainEarningsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.green[600]!, Colors.green[400]!],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.green.withOpacity(0.3),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          const Text(
            "Gains d'aujourd'hui",
            style: TextStyle(
              color: Colors.white70,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${_stats['today'].toStringAsFixed(0)} FCFA',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 36,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${_stats['todayCount']} livraison${_stats['todayCount'] > 1 ? 's' : ''}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsRow() {
    return Row(
      children: [
        Expanded(
          child: _buildStatCard(
            'Cette semaine',
            '${_stats['week'].toStringAsFixed(0)} F',
            '${_stats['weekCount']} livr.',
            Colors.blue,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildStatCard(
            'Ce mois',
            '${_stats['month'].toStringAsFixed(0)} F',
            '${_stats['monthCount']} livr.',
            Colors.purple,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildStatCard(
            'Total',
            '${_stats['total'].toStringAsFixed(0)} F',
            '${_stats['totalCount']} livr.',
            Colors.orange,
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard(String title, String value, String subtitle, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        children: [
          Text(
            title,
            style: TextStyle(
              color: Colors.grey[600],
              fontSize: 11,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: color,
            ),
          ),
          Text(
            subtitle,
            style: TextStyle(
              color: Colors.grey[500],
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodCards() {
    return Column(
      children: [
        _buildPeriodRow('Aujourd\'hui', _stats['today'], _stats['todayCount'], Icons.today),
        _buildPeriodRow('Cette semaine', _stats['week'], _stats['weekCount'], Icons.date_range),
        _buildPeriodRow('Ce mois', _stats['month'], _stats['monthCount'], Icons.calendar_month),
        _buildPeriodRow('Total', _stats['total'], _stats['totalCount'], Icons.all_inclusive),
      ],
    );
  }

  Widget _buildPeriodRow(String period, double amount, int count, IconData icon) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: Colors.green[700], size: 24),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    period,
                    style: const TextStyle(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    '$count livraison${count > 1 ? 's' : ''}',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
            Text(
              '${amount.toStringAsFixed(0)} FCFA',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: Colors.green[700],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentEarningsList() {
    if (_recentEarnings.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.grey[100],
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Column(
            children: [
              Icon(Icons.receipt_long, size: 48, color: Colors.grey[400]),
              const SizedBox(height: 8),
              Text(
                'Aucune livraison récente',
                style: TextStyle(color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: _recentEarnings.map((earning) {
        final completedAt = DateTime.tryParse(earning['delivered_at'] ?? earning['created_at'] ?? '');
        final dateStr = completedAt != null 
            ? DateFormat('dd/MM à HH:mm').format(completedAt)
            : 'Date inconnue';
        final fee = (earning['delivery_fee'] ?? 0) * 0.8;
        
        return ListTile(
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.green[100],
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.check, color: Colors.green[700]),
          ),
          title: Text('Livraison terminée'),
          subtitle: Text(dateStr),
          trailing: Text(
            '+${fee.toStringAsFixed(0)} F',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.green[700],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildPaymentInfo() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.blue[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue[200]!),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: Colors.blue[700]),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Information de paiement',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.blue[700],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Vous recevez 80% des frais de livraison. Les paiements sont effectués chaque semaine sur votre compte mobile money.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.blue[700],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNav() {
    return BottomNavigationBar(
      currentIndex: 2,
      onTap: (index) {
        switch (index) {
          case 0:
            context.go('/delivery/dashboard');
            break;
          case 1:
            context.push('/delivery/history');
            break;
          case 2:
            // Déjà sur les gains
            break;
        }
      },
      items: const [
        BottomNavigationBarItem(
          icon: Icon(Icons.dashboard),
          label: 'Accueil',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.history),
          label: 'Historique',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.account_balance_wallet),
          label: 'Gains',
        ),
      ],
    );
  }
}
