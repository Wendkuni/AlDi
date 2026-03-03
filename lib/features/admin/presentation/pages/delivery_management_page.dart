import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/services/supabase_service.dart';

/// Page de gestion des livreurs
class DeliveryManagementPage extends StatefulWidget {
  final bool embedded;
  
  const DeliveryManagementPage({super.key, this.embedded = false});

  @override
  State<DeliveryManagementPage> createState() => _DeliveryManagementPageState();
}

class _DeliveryManagementPageState extends State<DeliveryManagementPage>
    with SingleTickerProviderStateMixin {
  final _supabase = SupabaseService.client;
  late TabController _tabController;

  List<Map<String, dynamic>> _pendingDeliverers = [];
  List<Map<String, dynamic>> _activeDeliverers = [];
  List<Map<String, dynamic>> _inactiveDeliverers = [];
  
  bool _isLoading = true;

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
      // ⚡ OPTIMISATION: Charger users et delivery_persons en parallèle
      final results = await Future.wait([
        _supabase
            .from('users')
            .select()
            .eq('user_type', 'delivery')
            .order('created_at', ascending: false)
            .limit(300),
        _supabase
            .from('delivery_persons')
            .select()
            .limit(300),
      ]);
      
      final deliveryUsers = List<Map<String, dynamic>>.from(results[0]);
      final deliveryPersonsData = List<Map<String, dynamic>>.from(results[1]);
      
      // Créer un map des delivery_persons par user_id pour accès rapide O(1)
      final deliveryInfoMap = <String, Map<String, dynamic>>{};
      for (var dp in deliveryPersonsData) {
        deliveryInfoMap[dp['user_id']] = dp;
      }
      
      // Associer les infos delivery sans requête supplémentaire
      for (var user in deliveryUsers) {
        user['delivery_info'] = deliveryInfoMap[user['id']];
      }

      // Séparer en catégories basé sur le champ 'status' de la table delivery_persons
      // status: 'pending', 'active', 'suspended', 'rejected'
      _pendingDeliverers = deliveryUsers.where((u) {
        final info = u['delivery_info'] as Map<String, dynamic>?;
        // En attente = pas de profil OU status pending OU pas encore vérifié
        return info == null || 
               info['status'] == 'pending' || 
               (info['status'] != 'active' && info['id_card_verified'] != true);
      }).toList();

      _activeDeliverers = deliveryUsers.where((u) {
        final info = u['delivery_info'] as Map<String, dynamic>?;
        // Actif = status 'active'
        return info != null && info['status'] == 'active';
      }).toList();

      _inactiveDeliverers = deliveryUsers.where((u) {
        final info = u['delivery_info'] as Map<String, dynamic>?;
        // Inactif = status 'suspended' ou 'rejected' (mais pas pending)
        return info != null && 
               (info['status'] == 'suspended' || info['status'] == 'rejected');
      }).toList();

    } catch (e) {
      debugPrint('Error loading deliverers: $e');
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
    final tabBar = TabBar(
      controller: _tabController,
      labelColor: widget.embedded ? Colors.indigo : Colors.white,
      unselectedLabelColor: widget.embedded ? Colors.grey : Colors.white70,
      indicatorColor: widget.embedded ? Colors.indigo : Colors.white,
      tabs: [
        Tab(
          icon: Badge(
            isLabelVisible: _pendingDeliverers.isNotEmpty,
            label: Text('${_pendingDeliverers.length}'),
            backgroundColor: Colors.orange,
            child: const Icon(Icons.pending_actions),
          ),
          text: 'En attente',
        ),
        Tab(
          icon: Badge(
            isLabelVisible: _activeDeliverers.isNotEmpty,
            label: Text('${_activeDeliverers.length}'),
            backgroundColor: Colors.green,
            child: const Icon(Icons.delivery_dining),
          ),
          text: 'Actifs',
        ),
        Tab(
          icon: const Icon(Icons.pause_circle),
          text: 'Inactifs (${_inactiveDeliverers.length})',
        ),
      ],
    );
    
    final body = Column(
      children: [
        if (widget.embedded)
          Container(
            color: Colors.grey.shade100,
            child: tabBar,
          ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildDeliverersList(_pendingDeliverers, isPending: true),
                    _buildDeliverersList(_activeDeliverers, isActive: true),
                    _buildDeliverersList(_inactiveDeliverers),
                  ],
                ),
        ),
      ],
    );
    
    if (widget.embedded) {
      return body;
    }
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Livreurs'),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        bottom: tabBar,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildDeliverersList(_pendingDeliverers, isPending: true),
                _buildDeliverersList(_activeDeliverers, isActive: true),
                _buildDeliverersList(_inactiveDeliverers),
              ],
            ),
    );
  }

  Widget _buildDeliverersList(
    List<Map<String, dynamic>> deliverers, {
    bool isPending = false,
    bool isActive = false,
  }) {
    if (deliverers.isEmpty) {
      return _buildEmptyState(
        icon: isPending ? Icons.hourglass_empty : (isActive ? Icons.delivery_dining : Icons.pause_circle),
        title: isPending 
            ? 'Aucun livreur en attente' 
            : (isActive ? 'Aucun livreur actif' : 'Aucun livreur inactif'),
        subtitle: isPending 
            ? 'Les nouvelles demandes apparaîtront ici'
            : (isActive ? 'Activez les livreurs en attente' : ''),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: deliverers.length,
      itemBuilder: (context, index) => _buildDelivererCard(
        deliverers[index],
        isPending: isPending,
        isActive: isActive,
      ),
    );
  }

  Widget _buildDelivererCard(
    Map<String, dynamic> user, {
    bool isPending = false,
    bool isActive = false,
  }) {
    final deliveryInfo = user['delivery_info'] as Map<String, dynamic>?;
    final createdAt = DateTime.tryParse(user['created_at'] ?? '');
    final isBanned = user['is_banned'] == true;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // En-tête
            Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: isActive ? Colors.green[100] : (isPending ? Colors.orange[100] : Colors.grey[200]),
                  backgroundImage: user['profile_image_url'] != null
                      ? NetworkImage(user['profile_image_url'])
                      : null,
                  child: user['profile_image_url'] == null
                      ? Icon(
                          Icons.delivery_dining,
                          size: 30,
                          color: isActive ? Colors.green : (isPending ? Colors.orange : Colors.grey),
                        )
                      : null,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              user['full_name'] ?? 'Sans nom',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (isBanned)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.red[100],
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                'BANNI',
                                style: TextStyle(
                                  color: Colors.red,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        user['email'] ?? '',
                        style: TextStyle(color: Colors.grey[600]),
                      ),
                      Text(
                        user['phone'] ?? '',
                        style: TextStyle(color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
                // Badge statut
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: isActive 
                        ? Colors.green[100] 
                        : (isPending ? Colors.orange[100] : Colors.grey[200]),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isActive ? Icons.check_circle : (isPending ? Icons.pending : Icons.pause_circle),
                        size: 16,
                        color: isActive ? Colors.green : (isPending ? Colors.orange : Colors.grey),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isActive ? 'Actif' : (isPending ? 'En attente' : 'Inactif'),
                        style: TextStyle(
                          color: isActive ? Colors.green[700] : (isPending ? Colors.orange[700] : Colors.grey[700]),
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Infos du véhicule
            if (deliveryInfo != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue[50],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '🚗 Véhicule',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    _buildInfoRow(Icons.motorcycle, 'Type: ${deliveryInfo['vehicle_type'] ?? 'Non spécifié'}'),
                    _buildInfoRow(Icons.confirmation_number, 'Immatriculation: ${deliveryInfo['vehicle_plate'] ?? 'Non fournie'}'),
                    if (deliveryInfo['vehicle_brand'] != null)
                      _buildInfoRow(Icons.directions_car, 'Marque: ${deliveryInfo['vehicle_brand']}'),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Documents (pour les en attente)
            if (isPending && deliveryInfo != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '📄 Documents à vérifier',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    // Utiliser le bon champ: id_card_url (pas id_document_url)
                    _buildDocumentLink('Pièce d\'identité (CNIB)', deliveryInfo['id_card_url']),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          deliveryInfo['id_card_verified'] == true 
                              ? Icons.verified 
                              : Icons.pending,
                          size: 16,
                          color: deliveryInfo['id_card_verified'] == true 
                              ? Colors.green 
                              : Colors.orange,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          deliveryInfo['id_card_verified'] == true 
                              ? 'Identité vérifiée ✓' 
                              : 'En attente de vérification',
                          style: TextStyle(
                            fontSize: 12,
                            color: deliveryInfo['id_card_verified'] == true 
                                ? Colors.green 
                                : Colors.orange,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Stats (pour les actifs)
            if (isActive && deliveryInfo != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green[50],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildStatItem('Livraisons', '${deliveryInfo['total_deliveries'] ?? 0}', Icons.local_shipping),
                    _buildStatItem('Note', '${deliveryInfo['rating']?.toStringAsFixed(1) ?? '0.0'}', Icons.star),
                    _buildStatItem('En ligne', deliveryInfo['is_online'] == true ? 'Oui' : 'Non', Icons.wifi),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Date d'inscription
            if (createdAt != null)
              Text(
                '📅 Inscrit le ${DateFormat('dd/MM/yyyy à HH:mm').format(createdAt)}',
                style: TextStyle(color: Colors.grey[600], fontSize: 12),
              ),

            const Divider(height: 24),

            // Actions
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (isPending) ...[
                  TextButton.icon(
                    onPressed: () => _rejectDeliverer(user),
                    icon: const Icon(Icons.close, color: Colors.red),
                    label: const Text('Rejeter', style: TextStyle(color: Colors.red)),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: () => _activateDeliverer(user),
                    icon: const Icon(Icons.check),
                    label: const Text('Activer'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ] else if (isActive) ...[
                  TextButton.icon(
                    onPressed: () => _deactivateDeliverer(user),
                    icon: const Icon(Icons.pause, color: Colors.orange),
                    label: const Text('Désactiver', style: TextStyle(color: Colors.orange)),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: () => _toggleBanDeliverer(user),
                    icon: Icon(
                      isBanned ? Icons.check_circle : Icons.block,
                      color: isBanned ? Colors.green : Colors.red,
                    ),
                    label: Text(
                      isBanned ? 'Débannir' : 'Bannir',
                      style: TextStyle(color: isBanned ? Colors.green : Colors.red),
                    ),
                  ),
                ] else ...[
                  ElevatedButton.icon(
                    onPressed: () => _activateDeliverer(user),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Réactiver'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 16, color: Colors.grey[600]),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(color: Colors.grey[700]))),
        ],
      ),
    );
  }

  Widget _buildDocumentLink(String label, String? url) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            url != null ? Icons.check_circle : Icons.cancel,
            size: 18,
            color: url != null ? Colors.green : Colors.red,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(label)),
          if (url != null)
            TextButton.icon(
              onPressed: () => _showDocument(label, url),
              icon: const Icon(Icons.visibility, size: 18),
              label: const Text('Voir'),
            ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value, IconData icon) {
    return Column(
      children: [
        Icon(icon, color: Colors.green[700]),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.green[700],
          ),
        ),
        Text(label, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
      ],
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 80, color: Colors.grey[300]),
          const SizedBox(height: 16),
          Text(
            title,
            style: TextStyle(fontSize: 18, color: Colors.grey[600], fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(subtitle, style: TextStyle(color: Colors.grey[500])),
        ],
      ),
    );
  }

  void _showDocument(String label, String url) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(label),
        content: SizedBox(
          width: double.maxFinite,
          height: 400,
          child: Image.network(
            url,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              return Center(
                child: CircularProgressIndicator(
                  value: progress.expectedTotalBytes != null
                      ? progress.cumulativeBytesLoaded / progress.expectedTotalBytes!
                      : null,
                ),
              );
            },
            errorBuilder: (_, __, ___) => const Center(
              child: Text('Impossible de charger le document'),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  // ============================================
  // ACTIONS
  // ============================================
  Future<void> _activateDeliverer(Map<String, dynamic> user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green),
            SizedBox(width: 8),
            Text('Activer le livreur'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Activer "${user['full_name']}" en tant que livreur ?'),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green[50],
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('✅ Le livreur pourra:'),
                  SizedBox(height: 8),
                  Text('• Recevoir des demandes de livraison'),
                  Text('• Voir les commandes à livrer'),
                  Text('• Accepter et effectuer des livraisons'),
                ],
              ),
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
            icon: const Icon(Icons.check),
            label: const Text('Activer'),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      debugPrint('🔄 Activating deliverer via RPC: ${user['id']} - ${user['full_name']}');
      
      // Utiliser la fonction RPC avec SECURITY DEFINER
      final response = await _supabase.rpc('admin_activate_deliverer', params: {
        'user_id_param': user['id'],
      });
      
      debugPrint('✅ Deliverer activation RPC response: $response');
      
      if (response == null) {
        throw Exception('Réponse vide du serveur');
      }
      
      final result = response as Map<String, dynamic>;
      
      if (result['success'] != true) {
        throw Exception(result['error'] ?? 'Erreur inconnue');
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ "${user['full_name']}" est maintenant actif !'),
            backgroundColor: Colors.green,
          ),
        );
      }

      _loadData();
    } catch (e) {
      debugPrint('❌ Error activating deliverer: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _deactivateDeliverer(Map<String, dynamic> user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Désactiver le livreur'),
        content: Text('Désactiver "${user['full_name']}" temporairement ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            child: const Text('Désactiver'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      debugPrint('🔄 Deactivating deliverer via RPC: ${user['id']} - ${user['full_name']}');
      
      // Utiliser la fonction RPC avec SECURITY DEFINER
      final response = await _supabase.rpc('admin_deactivate_deliverer', params: {
        'user_id_param': user['id'],
      });
      
      debugPrint('✅ Deliverer deactivation RPC response: $response');
      
      if (response == null) {
        throw Exception('Réponse vide du serveur');
      }
      
      final result = response as Map<String, dynamic>;
      
      if (result['success'] != true) {
        throw Exception(result['error'] ?? 'Erreur inconnue');
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Livreur désactivé'), backgroundColor: Colors.orange),
        );
      }

      _loadData();
    } catch (e) {
      debugPrint('❌ Error deactivating deliverer: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _rejectDeliverer(Map<String, dynamic> user) async {
    final reasonController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.close, color: Colors.red),
            SizedBox(width: 8),
            Text('Rejeter la demande'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Rejeter la demande de "${user['full_name']}" ?'),
            const SizedBox(height: 16),
            TextField(
              controller: reasonController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Raison du rejet (optionnel)',
                hintText: 'Ex: Documents incomplets, véhicule non conforme...',
                border: OutlineInputBorder(),
              ),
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
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Rejeter'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      debugPrint('🔄 Rejecting deliverer via RPC: ${user['id']} - ${user['full_name']}');
      
      // Utiliser la fonction RPC avec SECURITY DEFINER
      final response = await _supabase.rpc('admin_reject_deliverer', params: {
        'user_id_param': user['id'],
        'rejection_reason_param': reasonController.text.isNotEmpty ? reasonController.text : null,
      });
      
      debugPrint('✅ Deliverer rejection RPC response: $response');
      
      if (response == null) {
        throw Exception('Réponse vide du serveur');
      }
      
      final result = response as Map<String, dynamic>;
      
      if (result['success'] != true) {
        throw Exception(result['error'] ?? 'Erreur inconnue');
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Demande de "${user['full_name']}" rejetée'),
            backgroundColor: Colors.red,
          ),
        );
      }

      _loadData();
    } catch (e) {
      debugPrint('❌ Error rejecting deliverer: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _toggleBanDeliverer(Map<String, dynamic> user) async {
    final willBan = user['is_banned'] != true;

    try {
      await _supabase.from('users').update({
        'is_banned': willBan,
      }).eq('id', user['id']);

      if (willBan) {
        // Désactiver aussi le profil livreur via RPC
        try {
          await _supabase.rpc('admin_deactivate_deliverer', params: {
            'user_id_param': user['id'],
          });
        } catch (e) {
          debugPrint('Warning: Could not deactivate delivery profile: $e');
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(willBan ? 'Livreur banni' : 'Livreur débanni'),
            backgroundColor: willBan ? Colors.red : Colors.green,
          ),
        );
      }

      _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }
}
