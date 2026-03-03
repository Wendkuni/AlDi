import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../core/services/admin_log_service.dart';

/// Page de gestion des vendeurs et livreurs en attente d'activation
class VendorDeliveryManagementPage extends StatefulWidget {
  const VendorDeliveryManagementPage({super.key});

  @override
  State<VendorDeliveryManagementPage> createState() =>
      _VendorDeliveryManagementPageState();
}

class _VendorDeliveryManagementPageState
    extends State<VendorDeliveryManagementPage>
    with SingleTickerProviderStateMixin {
  final _supabase = SupabaseService.client;
  late TabController _tabController;

  List<Map<String, dynamic>> _pendingVendors = [];
  List<Map<String, dynamic>> _allVendors = [];
  List<Map<String, dynamic>> _pendingDelivery = [];
  List<Map<String, dynamic>> _allDelivery = [];
  List<Map<String, dynamic>> _pendingShops = [];
  
  bool _isLoading = true;
  Map<String, dynamic> _stats = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      // Charger les vendeurs
      final vendorsResponse = await _supabase
          .from('users')
          .select()
          .eq('user_type', 'vendor')
          .order('created_at', ascending: false);
      
      _allVendors = List<Map<String, dynamic>>.from(vendorsResponse);
      _pendingVendors = _allVendors
          .where((v) => v['is_active'] != true || v['is_banned'] == true)
          .toList();

      // Charger les boutiques en attente de vérification (sans join complexe)
      try {
        final shopsResponse = await _supabase
            .from('shops')
            .select()
            .eq('is_verified', false)
            .order('created_at', ascending: false);
        
        _pendingShops = List<Map<String, dynamic>>.from(shopsResponse);
        
        // Récupérer les infos des vendeurs pour chaque boutique
        for (var shop in _pendingShops) {
          final vendorId = shop['vendor_id'];
          if (vendorId != null) {
            final vendorData = _allVendors.firstWhere(
              (v) => v['id'] == vendorId,
              orElse: () => {'full_name': 'Inconnu', 'email': '', 'phone': ''},
            );
            shop['vendor'] = vendorData;
          }
        }
      } catch (e) {
        debugPrint('Erreur chargement boutiques: $e');
        _pendingShops = [];
      }

      // Charger les livreurs (sans join complexe)
      try {
        final deliveryResponse = await _supabase
            .from('delivery_persons')
            .select()
            .order('created_at', ascending: false);
        
        _allDelivery = List<Map<String, dynamic>>.from(deliveryResponse);
        
        // Récupérer les infos utilisateur pour chaque livreur
        for (var delivery in _allDelivery) {
          final userId = delivery['user_id'];
          if (userId != null) {
            try {
              final userResponse = await _supabase
                  .from('users')
                  .select('full_name, email, phone')
                  .eq('id', userId)
                  .maybeSingle();
              delivery['user'] = userResponse ?? {'full_name': 'Inconnu', 'email': '', 'phone': ''};
            } catch (_) {
              delivery['user'] = {'full_name': 'Inconnu', 'email': '', 'phone': ''};
            }
          }
        }
        
        _pendingDelivery = _allDelivery
            .where((d) => d['is_active'] != true)
            .toList();
      } catch (e) {
        debugPrint('Erreur chargement livreurs: $e');
        _allDelivery = [];
        _pendingDelivery = [];
      }

      // Stats
      _stats = {
        'total_vendors': _allVendors.length,
        'active_vendors': _allVendors.where((v) => v['is_active'] == true).length,
        'pending_vendors': _pendingVendors.length,
        'pending_shops': _pendingShops.length,
        'total_delivery': _allDelivery.length,
        'active_delivery': _allDelivery.where((d) => d['is_active'] == true).length,
        'pending_delivery': _pendingDelivery.length,
      };

    } catch (e) {
      debugPrint('Error loading data: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vendeurs & Livreurs'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: [
            Tab(
              icon: Badge(
                isLabelVisible: _pendingShops.isNotEmpty,
                label: Text('${_pendingShops.length}'),
                child: const Icon(Icons.store),
              ),
              text: 'Boutiques',
            ),
            Tab(
              icon: Badge(
                isLabelVisible: _pendingVendors.isNotEmpty,
                label: Text('${_pendingVendors.length}'),
                child: const Icon(Icons.person),
              ),
              text: 'Vendeurs',
            ),
            Tab(
              icon: Badge(
                isLabelVisible: _pendingDelivery.isNotEmpty,
                label: Text('${_pendingDelivery.length}'),
                child: const Icon(Icons.delivery_dining),
              ),
              text: 'Livreurs',
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Stats banner
                _buildStatsBanner(),
                // Tabs
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildShopsTab(),
                      _buildVendorsTab(),
                      _buildDeliveryTab(),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  // ============================================
  // STATS BANNER
  // ============================================
  Widget _buildStatsBanner() {
    return Container(
      padding: const EdgeInsets.all(16),
      color: Colors.teal.shade50,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildStatItem('Vendeurs', '${_stats['active_vendors'] ?? 0}/${_stats['total_vendors'] ?? 0}', Colors.blue),
          _buildStatItem('Boutiques en attente', '${_stats['pending_shops'] ?? 0}', Colors.orange),
          _buildStatItem('Livreurs', '${_stats['active_delivery'] ?? 0}/${_stats['total_delivery'] ?? 0}', Colors.green),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
        ),
      ],
    );
  }

  // ============================================
  // TAB 1: BOUTIQUES
  // ============================================
  Widget _buildShopsTab() {
    if (_pendingShops.isEmpty) {
      return _buildEmptyState(
        'Aucune boutique en attente',
        'Toutes les boutiques ont été vérifiées',
        Icons.store_outlined,
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _pendingShops.length,
      itemBuilder: (context, index) => _buildShopCard(_pendingShops[index]),
    );
  }

  Widget _buildShopCard(Map<String, dynamic> shop) {
    final vendor = shop['vendor'] as Map<String, dynamic>?;
    
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header avec logo
            Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundImage: shop['logo_url'] != null
                      ? NetworkImage(shop['logo_url'])
                      : null,
                  child: shop['logo_url'] == null
                      ? const Icon(Icons.store, size: 30)
                      : null,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        shop['name'] ?? 'Boutique sans nom',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Par: ${vendor?['full_name'] ?? 'Inconnu'}',
                        style: TextStyle(color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'EN ATTENTE',
                    style: TextStyle(
                      color: Colors.orange,
                      fontWeight: FontWeight.bold,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            // Infos
            _buildInfoRow(Icons.description, shop['description'] ?? 'Pas de description'),
            _buildInfoRow(Icons.location_on, shop['address'] ?? 'Adresse non renseignée'),
            _buildInfoRow(Icons.phone, vendor?['phone'] ?? 'N/A'),
            _buildInfoRow(Icons.email, vendor?['email'] ?? 'N/A'),
            _buildInfoRow(Icons.calendar_today, 'Créée le ${_formatDate(shop['created_at'])}'),
            const SizedBox(height: 16),
            // Actions
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _rejectShop(shop),
                  icon: const Icon(Icons.close, color: Colors.red),
                  label: const Text('Rejeter', style: TextStyle(color: Colors.red)),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: () => _verifyShop(shop),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.check),
                  label: const Text('Vérifier'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ============================================
  // TAB 2: VENDEURS
  // ============================================
  Widget _buildVendorsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_pendingVendors.isNotEmpty) ...[
          const Text(
            '⏳ Comptes en attente/bloqués',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          ..._pendingVendors.map((v) => _buildVendorCard(v, isPending: true)),
          const SizedBox(height: 24),
        ],
        const Text(
          '✅ Tous les vendeurs',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        ..._allVendors.map((v) => _buildVendorCard(v, isPending: false)),
        if (_allVendors.isEmpty)
          _buildEmptyState('Aucun vendeur', 'Les vendeurs apparaîtront ici', Icons.person_outlined),
      ],
    );
  }

  Widget _buildVendorCard(Map<String, dynamic> vendor, {required bool isPending}) {
    final isActive = vendor['is_active'] == true;
    final isBanned = vendor['is_banned'] == true;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundImage: vendor['avatar_url'] != null
              ? NetworkImage(vendor['avatar_url'])
              : null,
          child: vendor['avatar_url'] == null
              ? Text((vendor['full_name'] ?? 'V')[0].toUpperCase())
              : null,
        ),
        title: Text(vendor['full_name'] ?? 'Sans nom'),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(vendor['email'] ?? ''),
            Row(
              children: [
                Icon(
                  isActive ? Icons.check_circle : Icons.cancel,
                  size: 14,
                  color: isActive ? Colors.green : Colors.grey,
                ),
                const SizedBox(width: 4),
                Text(
                  isActive ? 'Actif' : 'Inactif',
                  style: TextStyle(
                    color: isActive ? Colors.green : Colors.grey,
                    fontSize: 12,
                  ),
                ),
                if (isBanned) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'BANNI',
                      style: TextStyle(color: Colors.red, fontSize: 10),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (value) => _handleVendorAction(vendor, value),
          itemBuilder: (context) => [
            PopupMenuItem(
              value: isActive ? 'deactivate' : 'activate',
              child: Row(
                children: [
                  Icon(
                    isActive ? Icons.block : Icons.check,
                    color: isActive ? Colors.orange : Colors.green,
                  ),
                  const SizedBox(width: 8),
                  Text(isActive ? 'Désactiver' : 'Activer'),
                ],
              ),
            ),
            PopupMenuItem(
              value: isBanned ? 'unban' : 'ban',
              child: Row(
                children: [
                  Icon(
                    isBanned ? Icons.lock_open : Icons.lock,
                    color: isBanned ? Colors.green : Colors.red,
                  ),
                  const SizedBox(width: 8),
                  Text(isBanned ? 'Débannir' : 'Bannir'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'details',
              child: Row(
                children: [
                  Icon(Icons.info, color: Colors.blue),
                  SizedBox(width: 8),
                  Text('Détails'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================
  // TAB 3: LIVREURS
  // ============================================
  Widget _buildDeliveryTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_pendingDelivery.isNotEmpty) ...[
          const Text(
            '⏳ Livreurs en attente d\'activation',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          ..._pendingDelivery.map((d) => _buildDeliveryCard(d)),
          const SizedBox(height: 24),
        ],
        const Text(
          '🚚 Tous les livreurs',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        ..._allDelivery.map((d) => _buildDeliveryCard(d)),
        if (_allDelivery.isEmpty)
          _buildEmptyState('Aucun livreur', 'Les livreurs apparaîtront ici', Icons.delivery_dining_outlined),
      ],
    );
  }

  Widget _buildDeliveryCard(Map<String, dynamic> delivery) {
    final user = delivery['user'] as Map<String, dynamic>?;
    final isActive = delivery['is_active'] == true;
    final isAvailable = delivery['is_available'] == true;
    final rating = (delivery['rating'] ?? 0).toDouble();

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: isActive ? Colors.green : Colors.grey,
                  child: const Icon(Icons.delivery_dining, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?['full_name'] ?? 'Livreur inconnu',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        user?['phone'] ?? user?['email'] ?? '',
                        style: TextStyle(color: Colors.grey[600], fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isActive
                            ? Colors.green.withOpacity(0.2)
                            : Colors.orange.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        isActive ? 'ACTIF' : 'INACTIF',
                        style: TextStyle(
                          color: isActive ? Colors.green : Colors.orange,
                          fontWeight: FontWeight.bold,
                          fontSize: 10,
                        ),
                      ),
                    ),
                    if (isActive)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: isAvailable
                              ? Colors.blue.withOpacity(0.2)
                              : Colors.grey.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isAvailable ? 'Disponible' : 'En mission',
                          style: TextStyle(
                            color: isAvailable ? Colors.blue : Colors.grey,
                            fontSize: 10,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const Divider(height: 24),
            // Infos livreur
            Row(
              children: [
                _buildDeliveryInfo(Icons.two_wheeler, delivery['vehicle_type'] ?? 'N/A'),
                const SizedBox(width: 16),
                _buildDeliveryInfo(Icons.location_city, delivery['city'] ?? 'N/A'),
                const SizedBox(width: 16),
                _buildDeliveryInfo(
                  Icons.star,
                  rating > 0 ? rating.toStringAsFixed(1) : 'N/A',
                  color: Colors.amber,
                ),
                const SizedBox(width: 16),
                _buildDeliveryInfo(
                  Icons.local_shipping,
                  '${delivery['completed_deliveries'] ?? 0}',
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Actions
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (!isActive)
                  ElevatedButton.icon(
                    onPressed: () => _activateDelivery(delivery),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.check),
                    label: const Text('Activer'),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: () => _deactivateDelivery(delivery),
                    icon: const Icon(Icons.block, color: Colors.orange),
                    label: const Text('Désactiver', style: TextStyle(color: Colors.orange)),
                  ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => _showDeliveryDetails(delivery),
                  icon: const Icon(Icons.info_outline),
                  tooltip: 'Détails',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeliveryInfo(IconData icon, String value, {Color? color}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color ?? Colors.grey[600]),
        const SizedBox(width: 4),
        Text(value, style: TextStyle(color: Colors.grey[700], fontSize: 12)),
      ],
    );
  }

  // ============================================
  // ACTIONS
  // ============================================

  Future<void> _verifyShop(Map<String, dynamic> shop) async {
    try {
      await _supabase.from('shops').update({
        'is_verified': true,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', shop['id']);

      // Log
      final adminId = _supabase.auth.currentUser?.id;
      if (adminId != null) {
        await AdminLogService.logUpdate(
          adminId: adminId,
          targetType: 'shop',
          targetId: shop['id'],
          category: 'shops',
          oldData: {'is_verified': false},
          newData: {'is_verified': true},
        );
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ Boutique "${shop['name']}" vérifiée!'),
          backgroundColor: Colors.green,
        ),
      );
      _loadData();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _rejectShop(Map<String, dynamic> shop) async {
    final reason = await _showRejectDialog('Rejeter la boutique');
    if (reason == null) return;

    try {
      // Optionnel: supprimer ou marquer comme rejetée
      await _supabase.from('shops').delete().eq('id', shop['id']);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ Boutique "${shop['name']}" rejetée'),
          backgroundColor: Colors.red,
        ),
      );
      _loadData();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _handleVendorAction(Map<String, dynamic> vendor, String action) async {
    try {
      switch (action) {
        case 'activate':
          await _supabase.from('users').update({
            'is_active': true,
            'updated_at': DateTime.now().toIso8601String(),
          }).eq('id', vendor['id']);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('✅ Vendeur activé'), backgroundColor: Colors.green),
          );
          break;
        case 'deactivate':
          await _supabase.from('users').update({
            'is_active': false,
            'updated_at': DateTime.now().toIso8601String(),
          }).eq('id', vendor['id']);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('⏸️ Vendeur désactivé'), backgroundColor: Colors.orange),
          );
          break;
        case 'ban':
          await _supabase.from('users').update({
            'is_banned': true,
            'updated_at': DateTime.now().toIso8601String(),
          }).eq('id', vendor['id']);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('🚫 Vendeur banni'), backgroundColor: Colors.red),
          );
          break;
        case 'unban':
          await _supabase.from('users').update({
            'is_banned': false,
            'updated_at': DateTime.now().toIso8601String(),
          }).eq('id', vendor['id']);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('✅ Vendeur débanni'), backgroundColor: Colors.green),
          );
          break;
        case 'details':
          _showVendorDetails(vendor);
          return;
      }
      _loadData();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _activateDelivery(Map<String, dynamic> delivery) async {
    try {
      await _supabase.from('delivery_persons').update({
        'is_active': true,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', delivery['id']);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('✅ Livreur activé!'), backgroundColor: Colors.green),
      );
      _loadData();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _deactivateDelivery(Map<String, dynamic> delivery) async {
    try {
      await _supabase.from('delivery_persons').update({
        'is_active': false,
        'is_available': false,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', delivery['id']);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('⏸️ Livreur désactivé'), backgroundColor: Colors.orange),
      );
      _loadData();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
      );
    }
  }

  // ============================================
  // DIALOGS
  // ============================================

  Future<String?> _showRejectDialog(String title) async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Raison du rejet (optionnel)',
            hintText: 'Expliquez pourquoi...',
          ),
          maxLines: 3,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Rejeter'),
          ),
        ],
      ),
    );
  }

  void _showVendorDetails(Map<String, dynamic> vendor) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(vendor['full_name'] ?? 'Vendeur'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildInfoRow(Icons.email, vendor['email'] ?? 'N/A'),
              _buildInfoRow(Icons.phone, vendor['phone'] ?? 'N/A'),
              _buildInfoRow(Icons.location_on, vendor['address'] ?? 'N/A'),
              _buildInfoRow(Icons.location_city, vendor['city'] ?? 'N/A'),
              _buildInfoRow(Icons.calendar_today, 'Inscrit le ${_formatDate(vendor['created_at'])}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  void _showDeliveryDetails(Map<String, dynamic> delivery) {
    final user = delivery['user'] as Map<String, dynamic>?;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(user?['full_name'] ?? 'Livreur'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildInfoRow(Icons.email, user?['email'] ?? 'N/A'),
              _buildInfoRow(Icons.phone, user?['phone'] ?? 'N/A'),
              _buildInfoRow(Icons.two_wheeler, delivery['vehicle_type'] ?? 'N/A'),
              _buildInfoRow(Icons.credit_card, delivery['id_number'] ?? 'N/A'),
              _buildInfoRow(Icons.location_city, delivery['city'] ?? 'N/A'),
              _buildInfoRow(Icons.local_shipping, '${delivery['completed_deliveries'] ?? 0} livraisons'),
              _buildInfoRow(Icons.star, '${(delivery['rating'] ?? 0).toStringAsFixed(1)}/5'),
              _buildInfoRow(Icons.calendar_today, 'Inscrit le ${_formatDate(delivery['created_at'])}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  // ============================================
  // HELPERS
  // ============================================

  Widget _buildInfoRow(IconData icon, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Colors.grey[600]),
          const SizedBox(width: 12),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  Widget _buildEmptyState(String title, String subtitle, IconData icon) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 64, color: Colors.grey[300]),
            const SizedBox(height: 16),
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
            Text(subtitle, style: TextStyle(color: Colors.grey[600])),
          ],
        ),
      ),
    );
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null) return 'N/A';
    try {
      final date = DateTime.parse(dateStr);
      return DateFormat('dd/MM/yyyy').format(date);
    } catch (e) {
      return dateStr;
    }
  }
}
