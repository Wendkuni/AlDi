import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/gamification_service.dart';
import '../../domain/user_points_model.dart';
import '../../domain/coupon_model.dart';

class PointsShopPage extends StatefulWidget {
  const PointsShopPage({super.key});

  @override
  State<PointsShopPage> createState() => _PointsShopPageState();
}

class _PointsShopPageState extends State<PointsShopPage> {
  UserPointsModel? _userPoints;
  List<CouponModel> _myCoupons = [];
  bool _isLoading = true;
  
  // Récompenses disponibles à l'échange
  final List<ShopReward> _rewards = [
    // Coupons pourcentage
    ShopReward(
      id: 'coupon_5_percent',
      title: 'Coupon -5%',
      description: 'Réduction de 5% sur votre prochaine commande',
      pointsCost: 500,
      type: 'coupon_percent',
      value: 5,
      icon: Icons.percent,
      color: Colors.green,
    ),
    ShopReward(
      id: 'coupon_10_percent',
      title: 'Coupon -10%',
      description: 'Réduction de 10% sur votre prochaine commande',
      pointsCost: 1000,
      type: 'coupon_percent',
      value: 10,
      icon: Icons.percent,
      color: Colors.blue,
    ),
    ShopReward(
      id: 'coupon_15_percent',
      title: 'Coupon -15%',
      description: 'Réduction de 15% sur votre prochaine commande',
      pointsCost: 1500,
      type: 'coupon_percent',
      value: 15,
      icon: Icons.percent,
      color: Colors.purple,
    ),
    
    // Coupons montant fixe
    ShopReward(
      id: 'coupon_500_fcfa',
      title: 'Coupon 500 FCFA',
      description: 'Réduction de 500 FCFA sur votre prochaine commande',
      pointsCost: 800,
      type: 'coupon_fixed',
      value: 500,
      icon: Icons.money,
      color: Colors.orange,
    ),
    ShopReward(
      id: 'coupon_1000_fcfa',
      title: 'Coupon 1000 FCFA',
      description: 'Réduction de 1000 FCFA sur votre prochaine commande',
      pointsCost: 1500,
      type: 'coupon_fixed',
      value: 1000,
      icon: Icons.money,
      color: Colors.red,
    ),
    ShopReward(
      id: 'coupon_2000_fcfa',
      title: 'Coupon 2000 FCFA',
      description: 'Réduction de 2000 FCFA sur votre prochaine commande',
      pointsCost: 2800,
      type: 'coupon_fixed',
      value: 2000,
      icon: Icons.money,
      color: Colors.pink,
    ),
    
    // Livraison gratuite
    ShopReward(
      id: 'free_shipping',
      title: 'Livraison Gratuite',
      description: 'Livraison offerte sur votre prochaine commande',
      pointsCost: 600,
      type: 'free_shipping',
      value: 0,
      icon: Icons.local_shipping,
      color: Colors.teal,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    
    try {
      final points = await GamificationService.getUserPoints();
      final coupons = await GamificationService.getUserCouponsWithDetails();
      
      if (mounted) {
        setState(() {
          _userPoints = points;
          _myCoupons = coupons;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Erreur chargement boutique: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _redeemReward(ShopReward reward) async {
    if (_userPoints == null || _userPoints!.availablePoints < reward.pointsCost) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Vous avez besoin de ${reward.pointsCost} points'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    
    // Confirmation
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Confirmer l\'échange'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: reward.color.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(reward.icon, size: 40, color: reward.color),
            ),
            const SizedBox(height: 16),
            Text(
              reward.title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(
              'Coût: ${reward.pointsCost} points',
              style: TextStyle(color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            Text(
              'Solde après: ${_userPoints!.availablePoints - reward.pointsCost} points',
              style: const TextStyle(fontWeight: FontWeight.w500),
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
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              foregroundColor: Colors.white,
            ),
            child: const Text('Échanger'),
          ),
        ],
      ),
    );
    
    if (confirmed != true) return;
    
    // Effectuer l'échange
    try {
      final result = await GamificationService.redeemReward(reward);
      
      if (result['success'] && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${reward.title} obtenu ! Code: ${result['coupon_code']}'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 5),
          ),
        );
        _loadData();
      } else {
        throw Exception(result['message'] ?? 'Erreur');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/home');
            }
          },
        ),
        title: const Text('Boutique de Points'),
        actions: [
          if (_userPoints != null)
            Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.amber.withOpacity(0.2),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  const Icon(Icons.stars, color: Colors.amber, size: 18),
                  const SizedBox(width: 4),
                  Text(
                    '${_userPoints!.availablePoints}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.amber,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Points Card
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            AppTheme.primaryColor,
                            AppTheme.primaryColor.withOpacity(0.7),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.primaryColor.withOpacity(0.3),
                            blurRadius: 15,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          const Icon(Icons.stars, color: Colors.white, size: 48),
                          const SizedBox(height: 12),
                          Text(
                            '${_userPoints?.availablePoints ?? 0}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 42,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Text(
                            'Points disponibles',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _buildQuickAction(
                                icon: Icons.casino,
                                label: 'Roue',
                                onTap: () => context.push('/spin-wheel'),
                              ),
                              const SizedBox(width: 20),
                              _buildQuickAction(
                                icon: Icons.calendar_today,
                                label: 'Check-in',
                                onTap: () => context.push('/checkin'),
                              ),
                              const SizedBox(width: 20),
                              _buildQuickAction(
                                icon: Icons.person_add,
                                label: 'Parrainage',
                                onTap: () => context.push('/referral'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    
                    // Mes coupons
                    if (_myCoupons.isNotEmpty) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Mes Coupons',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          TextButton(
                            onPressed: () => _showMyCoupons(),
                            child: Text('Voir tout (${_myCoupons.length})'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 100,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          itemCount: _myCoupons.length > 3 ? 3 : _myCoupons.length,
                          itemBuilder: (context, index) {
                            final coupon = _myCoupons[index];
                            return Container(
                              width: 150,
                              margin: const EdgeInsets.only(right: 12),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppTheme.primaryColor.withOpacity(0.3),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    coupon.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    coupon.code,
                                    style: TextStyle(
                                      color: AppTheme.primaryColor,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    coupon.expiresAt != null
                                        ? 'Expire le ${_formatDate(coupon.expiresAt!)}'
                                        : 'Sans expiration',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey[500],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                    
                    // Récompenses disponibles
                    const Text(
                      'Échanger vos points',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Convertissez vos points en réductions',
                      style: TextStyle(
                        color: Colors.grey[600],
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 16),
                    
                    // Liste des récompenses
                    ...List.generate(_rewards.length, (index) {
                      final reward = _rewards[index];
                      final canAfford = _userPoints != null && 
                          _userPoints!.availablePoints >= reward.pointsCost;
                      
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(16),
                          leading: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: reward.color.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(reward.icon, color: reward.color),
                          ),
                          title: Text(
                            reward.title,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 4),
                              Text(
                                reward.description,
                                style: TextStyle(
                                  color: Colors.grey[600],
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  const Icon(Icons.stars, color: Colors.amber, size: 16),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${reward.pointsCost} points',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.amber,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          trailing: ElevatedButton(
                            onPressed: canAfford ? () => _redeemReward(reward) : null,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: canAfford 
                                  ? AppTheme.primaryColor 
                                  : Colors.grey[300],
                              foregroundColor: canAfford 
                                  ? Colors.white 
                                  : Colors.grey[600],
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: Text(canAfford ? 'Échanger' : 'Insuffisant'),
                          ),
                        ),
                      );
                    }),
                    
                    const SizedBox(height: 24),
                    
                    // Comment gagner des points
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.blue.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.lightbulb, color: Colors.blue[700]),
                              const SizedBox(width: 8),
                              Text(
                                'Comment gagner des points ?',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue[700],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _buildHowToEarn(Icons.calendar_today, 'Check-in quotidien', '+10-50 pts'),
                          _buildHowToEarn(Icons.casino, 'Roue de la fortune', 'Jusqu\'à 100 pts'),
                          _buildHowToEarn(Icons.person_add, 'Parrainer un ami', '+500 pts'),
                          _buildHowToEarn(Icons.shopping_bag, 'Acheter', '1% en points'),
                          _buildHowToEarn(Icons.star, 'Laisser un avis', '+20 pts'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildQuickAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHowToEarn(IconData icon, String action, String points) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Colors.blue[600]),
          const SizedBox(width: 8),
          Expanded(child: Text(action)),
          Text(
            points,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.blue[700],
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }

  void _showMyCoupons() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.7,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Colors.grey[200]!),
                ),
              ),
              child: Row(
                children: [
                  const Text(
                    'Mes Coupons',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _myCoupons.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.local_offer_outlined, size: 64, color: Colors.grey[400]),
                          const SizedBox(height: 16),
                          Text(
                            'Aucun coupon',
                            style: TextStyle(color: Colors.grey[600]),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _myCoupons.length,
                      itemBuilder: (context, index) {
                        final coupon = _myCoupons[index];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey[200]!),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.05),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      coupon.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: coupon.isValid
                                          ? Colors.green.withOpacity(0.1)
                                          : Colors.red.withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      coupon.isValid ? 'Valide' : 'Expiré',
                                      style: TextStyle(
                                        color: coupon.isValid ? Colors.green : Colors.red,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryColor.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.confirmation_number,
                                      size: 18,
                                      color: AppTheme.primaryColor,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      coupon.code,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.primaryColor,
                                        letterSpacing: 1,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (coupon.description != null) ...[
                                const SizedBox(height: 8),
                                Text(
                                  coupon.description!,
                                  style: TextStyle(
                                    color: Colors.grey[600],
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Text(
                                coupon.expiresAt != null
                                    ? 'Expire le ${_formatDate(coupon.expiresAt!)}'
                                    : 'Sans date d\'expiration',
                                style: TextStyle(
                                  color: Colors.grey[500],
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class ShopReward {
  final String id;
  final String title;
  final String description;
  final int pointsCost;
  final String type; // coupon_percent, coupon_fixed, free_shipping
  final int value;
  final IconData icon;
  final Color color;

  ShopReward({
    required this.id,
    required this.title,
    required this.description,
    required this.pointsCost,
    required this.type,
    required this.value,
    required this.icon,
    required this.color,
  });
}
