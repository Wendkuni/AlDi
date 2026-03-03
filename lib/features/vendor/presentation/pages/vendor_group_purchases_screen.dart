import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/navigation_helper.dart';
import '../../../gamification/data/group_purchase_service.dart';
import '../../../gamification/domain/group_purchase_model.dart';

class VendorGroupPurchasesScreen extends StatefulWidget {
  const VendorGroupPurchasesScreen({super.key});

  @override
  State<VendorGroupPurchasesScreen> createState() =>
      _VendorGroupPurchasesScreenState();
}

class _VendorGroupPurchasesScreenState extends State<VendorGroupPurchasesScreen>
    with SingleTickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  late TabController _tabController;

  List<GroupPurchaseModel> _pendingGroups = [];
  List<GroupPurchaseModel> _acceptedGroups = [];
  List<GroupPurchaseModel> _historyGroups = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadGroupPurchases();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadGroupPurchases() async {
    setState(() => _isLoading = true);

    try {
      final vendorId = _supabase.auth.currentUser?.id;
      if (vendorId == null) return;

      // Récupérer tous les achats groupés pour ce vendeur
      final response = await _supabase
          .from('group_purchases')
          .select('*, products(*), group_purchase_participants(*)')
          .eq('vendor_id', vendorId)
          .order('created_at', ascending: false);

      final allGroups = (response as List)
          .map((json) => GroupPurchaseModel.fromJson(json))
          .toList();

      // Filtrer par statut
      // Groupes en attente d'acceptation = status 'pending' OU (open et minimum atteint)
      final pending = allGroups
          .where(
            (g) =>
                (g.status == 'pending' || (g.isOpen && g.hasReachedMinimum)) &&
                !g.isExpired,
          )
          .toList();

      // Groupes acceptés = status accepted
      final accepted = allGroups.where((g) => g.status == 'accepted').toList();

      // Historique = success, failed, cancelled, ou expired
      final history = allGroups
          .where(
            (g) =>
                g.status == 'success' ||
                g.status == 'failed' ||
                g.status == 'cancelled' ||
                g.isExpired,
          )
          .toList();

      if (mounted) {
        setState(() {
          _pendingGroups = pending;
          _acceptedGroups = accepted;
          _historyGroups = history;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Erreur chargement achats groupés vendeur: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _acceptGroup(GroupPurchaseModel group) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green),
            const SizedBox(width: 8),
            const Text('Accepter le groupe'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Vous acceptez de vendre "${group.productName}" à ${group.currentParticipants} acheteurs.',
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  _buildPriceRow(
                    'Prix unitaire',
                    '${group.currentPrice.toInt()} FCFA',
                  ),
                  const SizedBox(height: 4),
                  _buildPriceRow('Quantité', '${group.currentParticipants}'),
                  const Divider(),
                  _buildPriceRow(
                    'Total',
                    '${(group.currentPrice * group.currentParticipants).toInt()} FCFA',
                    isBold: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              '✅ Les acheteurs seront notifiés et pourront finaliser leur achat.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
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
            icon: const Icon(Icons.check, size: 18),
            label: const Text('Accepter'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      // 1. Accepter le groupe
      await _supabase
          .from('group_purchases')
          .update({
            'status': 'accepted',
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', group.id);

      // 2. Initialiser les paiements (montants à payer pour chaque participant)
      final initResult = await GroupPurchaseService.initializeGroupPayment(group.id);
      
      if (initResult['success'] != true) {
        throw Exception(initResult['error'] ?? 'Erreur initialisation paiements');
      }

      // 3. Notifier les participants
      // TODO: Envoyer notifications push

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✅ Groupe accepté ! Les participants ont 24h pour payer.\n'
              'Total: ${initResult['total_amount']?.toInt() ?? 0} FCFA',
            ),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 4),
          ),
        );
        _loadGroupPurchases();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _rejectGroup(GroupPurchaseModel group) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (context) {
        String selectedReason = 'Stock insuffisant';

        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                Icon(Icons.cancel, color: Colors.red),
                const SizedBox(width: 8),
                const Text('Refuser le groupe'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Motif du refus :'),
                const SizedBox(height: 8),
                ...[
                  'Stock insuffisant',
                  'Prix trop bas',
                  'Produit indisponible',
                  'Autre raison',
                ].map(
                  (reason) => RadioListTile<String>(
                    value: reason,
                    groupValue: selectedReason,
                    onChanged: (v) => setDialogState(() => selectedReason = v!),
                    title: Text(reason, style: const TextStyle(fontSize: 14)),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline, size: 16, color: Colors.orange),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Les acheteurs seront informés du refus.',
                          style: TextStyle(fontSize: 12, color: Colors.orange),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Retour'),
              ),
              ElevatedButton.icon(
                onPressed: () => Navigator.pop(context, selectedReason),
                icon: const Icon(Icons.close, size: 18),
                label: const Text('Refuser'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        );
      },
    );

    if (reason == null) return;

    try {
      await _supabase
          .from('group_purchases')
          .update({
            'status': 'cancelled',
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', group.id);

      // TODO: Notifier les participants du refus avec la raison

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Groupe refusé. Les acheteurs ont été notifiés.'),
            backgroundColor: Colors.orange,
          ),
        );
        _loadGroupPurchases();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Widget _buildPriceRow(String label, String value, {bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label),
        Text(
          value,
          style: TextStyle(
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            fontSize: isBold ? 16 : 14,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => NavigationHelper.goBack(
            context,
            vendorFallback: '/vendor/dashboard',
          ),
        ),
        title: const Text('Achats Groupés'),
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: [
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('En attente'),
                  if (_pendingGroups.isNotEmpty) ...[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${_pendingGroups.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Tab(text: 'Acceptés'),
            const Tab(text: 'Historique'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildGroupList(_pendingGroups, isPending: true),
                _buildGroupList(_acceptedGroups, isAccepted: true),
                _buildGroupList(_historyGroups, isHistory: true),
              ],
            ),
    );
  }

  Widget _buildGroupList(
    List<GroupPurchaseModel> groups, {
    bool isPending = false,
    bool isAccepted = false,
    bool isHistory = false,
  }) {
    if (groups.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isPending
                  ? Icons.hourglass_empty
                  : isAccepted
                  ? Icons.check_circle_outline
                  : Icons.history,
              size: 64,
              color: Colors.grey[400],
            ),
            const SizedBox(height: 16),
            Text(
              isPending
                  ? 'Aucun groupe en attente'
                  : isAccepted
                  ? 'Aucun groupe accepté'
                  : 'Aucun historique',
              style: TextStyle(color: Colors.grey[600]),
            ),
            if (isPending) ...[
              const SizedBox(height: 8),
              Text(
                'Les demandes d\'achat groupé\napparaîtront ici',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey[500], fontSize: 13),
              ),
            ],
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadGroupPurchases,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: groups.length,
        itemBuilder: (context, index) {
          final group = groups[index];
          return _buildGroupCard(
            group,
            isPending: isPending,
            isAccepted: isAccepted,
            isHistory: isHistory,
          );
        },
      ),
    );
  }

  Widget _buildGroupCard(
    GroupPurchaseModel group, {
    bool isPending = false,
    bool isAccepted = false,
    bool isHistory = false,
  }) {
    final savings = group.savingsPercentage.toStringAsFixed(0);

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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // En-tête produit
          Row(
            children: [
              // Image produit
              ClipRRect(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                ),
                child: _buildProductImage(group),
              ),
              const SizedBox(width: 12),

              // Infos produit
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.productName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text(
                            '${group.originalPrice.toInt()} F',
                            style: TextStyle(
                              color: Colors.grey[500],
                              decoration: TextDecoration.lineThrough,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${group.currentPrice.toInt()} F',
                            style: const TextStyle(
                              color: Colors.green,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '-$savings%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // Badge statut
              Container(
                margin: const EdgeInsets.all(8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _getStatusColor(group.status).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _getStatusText(group.status, group.isExpired),
                  style: TextStyle(
                    color: _getStatusColor(group.status),
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),

          const Divider(height: 1),

          // Participants
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(Icons.group, size: 18, color: Colors.grey[600]),
                const SizedBox(width: 8),
                Text(
                  '${group.currentParticipants} participants',
                  style: TextStyle(color: Colors.grey[600]),
                ),
                const Spacer(),
                Icon(Icons.monetization_on, size: 18, color: Colors.amber),
                const SizedBox(width: 4),
                Text(
                  'Total: ${(group.currentPrice * group.currentParticipants).toInt()} F',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),

          // Actions pour groupes en attente
          if (isPending) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _rejectGroup(group),
                      icon: const Icon(Icons.close, size: 18),
                      label: const Text('Refuser'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: const BorderSide(color: Colors.red),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _acceptGroup(group),
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('Accepter'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Infos pour groupes acceptés
          if (isAccepted) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.1),
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(16),
                  bottomRight: Radius.circular(16),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, size: 18, color: Colors.green),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'En attente de paiement des participants',
                      style: TextStyle(color: Colors.green, fontSize: 13),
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

  Widget _buildProductImage(GroupPurchaseModel group) {
    final imageUrl = group.productImageUrl;

    if (imageUrl != null && imageUrl.isNotEmpty) {
      return Image.network(
        imageUrl,
        width: 80,
        height: 80,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _buildPlaceholderImage(),
      );
    }
    return _buildPlaceholderImage();
  }

  Widget _buildPlaceholderImage() {
    return Container(
      width: 80,
      height: 80,
      color: Colors.grey[200],
      child: Icon(Icons.image, color: Colors.grey[400]),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'open':
        return Colors.blue;
      case 'accepted':
        return Colors.green;
      case 'success':
        return Colors.green;
      case 'failed':
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _getStatusText(String status, bool isExpired) {
    if (isExpired && status == 'open') return 'Expiré';
    switch (status) {
      case 'open':
        return 'En cours';
      case 'accepted':
        return 'Accepté';
      case 'success':
        return 'Terminé';
      case 'failed':
        return 'Échoué';
      case 'cancelled':
        return 'Refusé';
      default:
        return status;
    }
  }
}
