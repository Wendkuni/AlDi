import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'dart:async';
import '../../../../core/theme/app_theme.dart';
import '../../data/flash_sale_service.dart';
import '../../domain/flash_sale_model.dart';
import '../widgets/flash_sale_card.dart';

class FlashSalesPage extends StatefulWidget {
  const FlashSalesPage({super.key});

  @override
  State<FlashSalesPage> createState() => _FlashSalesPageState();
}

class _FlashSalesPageState extends State<FlashSalesPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<FlashSaleModel> _activeFlashSales = [];
  List<FlashSaleModel> _upcomingFlashSales = [];
  bool _isLoading = true;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadFlashSales();
    
    // Rafraîchir toutes les 30 secondes
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _loadFlashSales();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadFlashSales() async {
    try {
      final active = await FlashSaleService.getCurrentFlashSales();
      final upcoming = await FlashSaleService.getUpcomingFlashSales();
      
      if (mounted) {
        setState(() {
          _activeFlashSales = active;
          _upcomingFlashSales = upcoming;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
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
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.accentColor,
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.flash_on, color: Colors.white, size: 18),
                  SizedBox(width: 4),
                  Text(
                    'FLASH',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Text('Ventes Flash'),
          ],
        ),
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: [
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.local_fire_department, size: 18),
                  const SizedBox(width: 4),
                  Text('En cours (${_activeFlashSales.length})'),
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.schedule, size: 18),
                  const SizedBox(width: 4),
                  Text('À venir (${_upcomingFlashSales.length})'),
                ],
              ),
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadFlashSales,
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Ventes en cours
                  _buildFlashSalesList(_activeFlashSales, isActive: true),
                  // Ventes à venir
                  _buildFlashSalesList(_upcomingFlashSales, isActive: false),
                ],
              ),
            ),
    );
  }

  Widget _buildFlashSalesList(List<FlashSaleModel> flashSales, {required bool isActive}) {
    if (flashSales.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isActive ? Icons.flash_off : Icons.hourglass_empty,
              size: 80,
              color: Colors.grey[400],
            ),
            const SizedBox(height: 16),
            Text(
              isActive 
                  ? 'Aucune vente flash en cours' 
                  : 'Aucune vente flash à venir',
              style: TextStyle(
                fontSize: 18,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isActive 
                  ? 'Revenez bientôt !' 
                  : 'De nouvelles ventes arrivent bientôt',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[500],
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: flashSales.length,
      itemBuilder: (context, index) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: FlashSaleCard(
            flashSale: flashSales[index],
            onTap: () => _showFlashSaleDetails(flashSales[index]),
            onBuyNow: isActive ? () => _handleBuyNow(flashSales[index]) : null,
          ),
        );
      },
    );
  }

  void _showFlashSaleDetails(FlashSaleModel flashSale) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => FlashSaleDetailSheet(flashSale: flashSale),
    );
  }

  Future<void> _handleBuyNow(FlashSaleModel flashSale) async {
    // Afficher un dialog de confirmation
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Acheter maintenant ?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(flashSale.productName),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  '${flashSale.originalPrice.toInt()} FCFA',
                  style: const TextStyle(
                    decoration: TextDecoration.lineThrough,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${flashSale.flashPrice.toInt()} FCFA',
                  style: const TextStyle(
                    color: AppTheme.accentColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Économie: ${flashSale.savings.toInt()} FCFA (-${flashSale.discountPercentage.toInt()}%)',
              style: const TextStyle(color: AppTheme.statusSuccess),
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
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentColor),
            child: const Text('Acheter'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final result = await FlashSaleService.purchaseFlashSale(
        flashSaleId: flashSale.id,
        quantity: 1,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['message']),
            backgroundColor: result['success'] ? AppTheme.statusSuccess : AppTheme.statusError,
          ),
        );

        if (result['success']) {
          _loadFlashSales();
          // TODO: Naviguer vers la page de commande
        }
      }
    }
  }
}

class FlashSaleDetailSheet extends StatelessWidget {
  final FlashSaleModel flashSale;

  const FlashSaleDetailSheet({super.key, required this.flashSale});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (context, scrollController) => Container(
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
            
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.all(20),
                children: [
                  // Image produit
                  if (flashSale.productImage != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        flashSale.productImage!,
                        height: 200,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          height: 200,
                          color: Colors.grey[200],
                          child: const Icon(Icons.image, size: 60),
                        ),
                      ),
                    ),
                  
                  const SizedBox(height: 16),
                  
                  // Badge Flash
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.accentColor,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          flashSale.badgeText,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '-${flashSale.discountPercentage.toInt()}%',
                        style: const TextStyle(
                          color: AppTheme.accentColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 24,
                        ),
                      ),
                    ],
                  ),
                  
                  const SizedBox(height: 12),
                  
                  // Nom du produit
                  Text(
                    flashSale.productName,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  
                  const SizedBox(height: 8),
                  
                  // Description
                  if (flashSale.description != null)
                    Text(
                      flashSale.description!,
                      style: TextStyle(
                        color: Colors.grey[600],
                        fontSize: 14,
                      ),
                    ),
                  
                  const SizedBox(height: 16),
                  
                  // Prix
                  Row(
                    children: [
                      Text(
                        '${flashSale.flashPrice.toInt()} FCFA',
                        style: const TextStyle(
                          color: AppTheme.accentColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 28,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${flashSale.originalPrice.toInt()} FCFA',
                        style: const TextStyle(
                          decoration: TextDecoration.lineThrough,
                          color: Colors.grey,
                          fontSize: 18,
                        ),
                      ),
                    ],
                  ),
                  
                  const SizedBox(height: 8),
                  
                  Text(
                    'Économisez ${flashSale.savings.toInt()} FCFA',
                    style: const TextStyle(
                      color: AppTheme.statusSuccess,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  
                  const SizedBox(height: 20),
                  
                  // Barre de stock
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${flashSale.soldCount} vendus',
                            style: const TextStyle(fontSize: 14),
                          ),
                          Text(
                            '${flashSale.remainingStock} restants',
                            style: TextStyle(
                              fontSize: 14,
                              color: flashSale.remainingStock < 5 ? AppTheme.accentColor : Colors.grey,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: flashSale.stockPercentage / 100,
                        backgroundColor: Colors.grey[200],
                        valueColor: AlwaysStoppedAnimation<Color>(
                          flashSale.stockPercentage > 80 ? AppTheme.accentColor : AppTheme.primaryColor,
                        ),
                      ),
                    ],
                  ),
                  
                  const SizedBox(height: 20),
                  
                  // Countdown
                  _CountdownTimer(flashSale: flashSale),
                  
                  const SizedBox(height: 20),
                  
                  // Infos supplémentaires
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.grey[100],
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      children: [
                        _InfoRow(
                          icon: Icons.person,
                          label: 'Maximum par personne',
                          value: '${flashSale.maxPerUser}',
                        ),
                        const Divider(),
                        _InfoRow(
                          icon: Icons.shopping_cart,
                          label: 'Commande minimum',
                          value: flashSale.minOrderAmount > 0 
                              ? '${flashSale.minOrderAmount.toInt()} FCFA' 
                              : 'Aucun',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            
            // Bouton Acheter
            if (flashSale.isActive && !flashSale.isSoldOut)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.withOpacity(0.2),
                      blurRadius: 10,
                      offset: const Offset(0, -2),
                    ),
                  ],
                ),
                child: SafeArea(
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        // TODO: Ajouter au panier ou acheter
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.accentColor,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'ACHETER MAINTENANT',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CountdownTimer extends StatefulWidget {
  final FlashSaleModel flashSale;

  const _CountdownTimer({required this.flashSale});

  @override
  State<_CountdownTimer> createState() => _CountdownTimerState();
}

class _CountdownTimerState extends State<_CountdownTimer> {
  Timer? _timer;
  Duration _remaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    _updateRemaining();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _updateRemaining());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _updateRemaining() {
    if (mounted) {
      setState(() {
        _remaining = widget.flashSale.timeRemaining;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hours = _remaining.inHours;
    final minutes = _remaining.inMinutes % 60;
    final seconds = _remaining.inSeconds % 60;

    final isStarted = widget.flashSale.isActive;
    final label = isStarted ? 'Se termine dans' : 'Commence dans';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isStarted ? AppTheme.accentColor.withOpacity(0.1) : Colors.blue[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isStarted ? AppTheme.accentColor.withOpacity(0.3) : Colors.blue[200]!,
        ),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              color: isStarted ? AppTheme.accentColor : Colors.blue[700],
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _TimeBox(value: hours, label: 'H'),
              const Text(':', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              _TimeBox(value: minutes, label: 'M'),
              const Text(':', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              _TimeBox(value: seconds, label: 'S'),
            ],
          ),
        ],
      ),
    );
  }
}

class _TimeBox extends StatelessWidget {
  final int value;
  final String label;

  const _TimeBox({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            value.toString().padLeft(2, '0'),
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Colors.grey[600]),
          const SizedBox(width: 8),
          Text(label, style: TextStyle(color: Colors.grey[600])),
          const Spacer(),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}
