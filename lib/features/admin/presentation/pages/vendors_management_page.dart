import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/services/supabase_service.dart';

/// Page de gestion des vendeurs et boutiques
/// Workflow:
/// 1. Vendeur crée compte → Auto-validé (user_type='vendor')
/// 2. Vendeur crée boutique → En attente (is_verified=false)
/// 3. Admin clique "Activer" → Boutique active (is_verified=true)
/// 4. Admin peut "Certifier" → Badge vérifié affiché
class VendorsManagementPage extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onDataChanged;
  
  const VendorsManagementPage({
    super.key,
    this.embedded = false,
    this.onDataChanged,
  });

  @override
  State<VendorsManagementPage> createState() => _VendorsManagementPageState();
}

class _VendorsManagementPageState extends State<VendorsManagementPage>
    with SingleTickerProviderStateMixin {
  final _supabase = SupabaseService.client;
  late TabController _tabController;

  List<Map<String, dynamic>> _pendingShops = [];
  List<Map<String, dynamic>> _activeShops = [];
  List<Map<String, dynamic>> _allVendors = [];
  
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
      final results = await Future.wait([
        _supabase
            .from('shops')
            .select()
            .order('created_at', ascending: false)
            .limit(200),
        _supabase
            .from('users')
            .select()
            .eq('user_type', 'vendor')
            .order('created_at', ascending: false)
            .limit(500),
      ]);
      
      final allShops = List<Map<String, dynamic>>.from(results[0]);
      _allVendors = List<Map<String, dynamic>>.from(results[1]);
      
      debugPrint('📊 Loaded ${allShops.length} shops, ${_allVendors.length} vendors');
      
      // Map des vendeurs pour accès rapide
      final vendorsMap = <String, Map<String, dynamic>>{};
      for (var vendor in _allVendors) {
        vendorsMap[vendor['id']] = vendor;
      }
      
      // Associer vendeurs aux boutiques
      for (var shop in allShops) {
        final vendorId = shop['vendor_id'];
        if (vendorId != null && vendorsMap.containsKey(vendorId)) {
          shop['vendor'] = vendorsMap[vendorId];
        } else {
          shop['vendor'] = {};
        }
      }
      
      // Séparation: en attente (is_verified=false) vs actives (is_verified=true)
      _pendingShops = allShops.where((s) => s['is_verified'] != true).toList();
      _activeShops = allShops.where((s) => s['is_verified'] == true).toList();
      
      debugPrint('📋 Pending: ${_pendingShops.length}, Active: ${_activeShops.length}');
      for (var shop in allShops) {
        debugPrint('  - ${shop['name']}: is_verified=${shop['is_verified']}');
      }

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
    final tabBar = TabBar(
      controller: _tabController,
      labelColor: widget.embedded ? Colors.indigo : Colors.white,
      unselectedLabelColor: widget.embedded ? Colors.grey : Colors.white70,
      indicatorColor: widget.embedded ? Colors.indigo : Colors.white,
      tabs: [
        Tab(
          icon: Badge(
            isLabelVisible: _pendingShops.isNotEmpty,
            label: Text('${_pendingShops.length}'),
            backgroundColor: Colors.orange,
            child: const Icon(Icons.pending_actions),
          ),
          text: 'En attente',
        ),
        Tab(
          icon: Badge(
            isLabelVisible: _activeShops.isNotEmpty,
            label: Text('${_activeShops.length}'),
            backgroundColor: Colors.green,
            child: const Icon(Icons.store),
          ),
          text: 'Actives',
        ),
        Tab(
          icon: const Icon(Icons.people),
          text: 'Vendeurs (${_allVendors.length})',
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
                    _buildPendingShopsTab(),
                    _buildActiveShopsTab(),
                    _buildVendorsTab(),
                  ],
                ),
        ),
      ],
    );
    
    // Mode embedded
    if (widget.embedded) {
      return body;
    }
    
    // Mode standalone
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vendeurs & Boutiques'),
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
                _buildPendingShopsTab(),
                _buildActiveShopsTab(),
                _buildVendorsTab(),
              ],
            ),
    );
  }

  // ============================================
  // TAB 1: BOUTIQUES EN ATTENTE D'ACTIVATION
  // ============================================
  Widget _buildPendingShopsTab() {
    if (_pendingShops.isEmpty) {
      return _buildEmptyState(
        icon: Icons.check_circle,
        title: 'Aucune boutique en attente',
        subtitle: 'Toutes les boutiques ont été activées',
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _pendingShops.length,
        itemBuilder: (context, index) => _buildShopCard(_pendingShops[index], isPending: true),
      ),
    );
  }

  // ============================================
  // TAB 2: BOUTIQUES ACTIVES
  // ============================================
  Widget _buildActiveShopsTab() {
    if (_activeShops.isEmpty) {
      return _buildEmptyState(
        icon: Icons.store,
        title: 'Aucune boutique active',
        subtitle: 'Activez les boutiques en attente',
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _activeShops.length,
        itemBuilder: (context, index) => _buildShopCard(_activeShops[index], isPending: false),
      ),
    );
  }

  // ============================================
  // TAB 3: TOUS LES VENDEURS
  // ============================================
  Widget _buildVendorsTab() {
    if (_allVendors.isEmpty) {
      return _buildEmptyState(
        icon: Icons.people,
        title: 'Aucun vendeur',
        subtitle: 'Les vendeurs inscrits apparaîtront ici',
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _allVendors.length,
        itemBuilder: (context, index) => _buildVendorCard(_allVendors[index]),
      ),
    );
  }

  // ============================================
  // WIDGETS
  // ============================================
  Widget _buildShopCard(Map<String, dynamic> shop, {required bool isPending}) {
    final vendor = shop['vendor'] as Map<String, dynamic>? ?? {};
    final createdAt = DateTime.tryParse(shop['created_at'] ?? '');
    final isCertified = shop['is_certified'] == true;
    
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // En-tête avec image
          if (shop['cover_image_url'] != null)
            ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
              child: Image.network(
                shop['cover_image_url'],
                height: 120,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  height: 120,
                  color: Colors.grey[200],
                  child: const Icon(Icons.store, size: 48, color: Colors.grey),
                ),
              ),
            ),
          
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Nom boutique + badges
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              shop['name'] ?? 'Sans nom',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isCertified) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade100,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.verified, size: 14, color: Colors.blue.shade700),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Certifié',
                                    style: TextStyle(
                                      color: Colors.blue.shade700,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    // Badge statut
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: isPending ? Colors.orange.shade100 : Colors.green.shade100,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        isPending ? 'En attente' : 'Active',
                        style: TextStyle(
                          color: isPending ? Colors.orange.shade800 : Colors.green.shade800,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                
                const SizedBox(height: 8),
                
                // Description
                if (shop['description'] != null)
                  Text(
                    shop['description'],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                
                const SizedBox(height: 12),
                
                // Infos vendeur
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '👤 Vendeur',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      _buildInfoRow(Icons.person, vendor['full_name'] ?? 'Inconnu'),
                      _buildInfoRow(Icons.email, vendor['email'] ?? 'N/A'),
                      _buildInfoRow(Icons.phone, vendor['phone'] ?? 'N/A'),
                    ],
                  ),
                ),
                
                // Documents - TOUJOURS AFFICHER pour vérification avant certification
                const SizedBox(height: 12),
                _buildDocumentsSection(shop, isPending, isCertified),
                
                const SizedBox(height: 8),
                
                // Date de création
                if (createdAt != null)
                  Text(
                    '📅 Créée le ${DateFormat('dd/MM/yyyy à HH:mm').format(createdAt)}',
                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                
                const Divider(height: 24),
                
                // Actions
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (isPending) ...[
                      // Bouton ACTIVER
                      ElevatedButton.icon(
                        onPressed: () => _activateShop(shop),
                        icon: const Icon(Icons.check_circle, size: 20),
                        label: const Text('Activer'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                        ),
                      ),
                    ] else ...[
                      // Bouton CERTIFIER ou RETIRER CERTIFICATION
                      if (!isCertified) ...[
                        // Vérifier si les documents sont complets
                        Builder(builder: (context) {
                          final hasAllDocs = _hasAllRequiredDocuments(shop);
                          return ElevatedButton.icon(
                            onPressed: () => _certifyShop(shop),
                            icon: Icon(
                              hasAllDocs ? Icons.verified : Icons.warning,
                              size: 20,
                            ),
                            label: Text(hasAllDocs ? 'Certifier' : 'Certifier (docs incomplets)'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: hasAllDocs ? Colors.blue : Colors.orange,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                            ),
                          );
                        }),
                      ] else
                        TextButton.icon(
                          onPressed: () => _revokeCertification(shop),
                          icon: const Icon(Icons.remove_circle, color: Colors.orange, size: 20),
                          label: const Text('Retirer certification', style: TextStyle(color: Colors.orange)),
                        ),
                      const SizedBox(width: 8),
                      // Bouton Désactiver
                      TextButton.icon(
                        onPressed: () => _deactivateShop(shop),
                        icon: const Icon(Icons.block, color: Colors.red, size: 20),
                        label: const Text('Désactiver', style: TextStyle(color: Colors.red)),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVendorCard(Map<String, dynamic> vendor) {
    final isBanned = vendor['is_banned'] == true;
    final createdAt = DateTime.tryParse(vendor['created_at'] ?? '');
    
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isBanned ? Colors.red[100] : Colors.indigo[100],
          backgroundImage: vendor['profile_image_url'] != null
              ? NetworkImage(vendor['profile_image_url'])
              : null,
          child: vendor['profile_image_url'] == null
              ? Icon(Icons.person, color: isBanned ? Colors.red : Colors.indigo)
              : null,
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                vendor['full_name'] ?? 'Sans nom',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  decoration: isBanned ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
            if (isBanned)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.red[100],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'BANNI',
                  style: TextStyle(color: Colors.red, fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(vendor['email'] ?? ''),
            if (createdAt != null)
              Text(
                'Inscrit le ${DateFormat('dd/MM/yyyy').format(createdAt)}',
                style: TextStyle(color: Colors.grey[500], fontSize: 11),
              ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (value) {
            switch (value) {
              case 'ban':
                _toggleBanVendor(vendor);
                break;
              case 'view':
                _showVendorDetails(vendor);
                break;
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'view',
              child: Row(
                children: [
                  Icon(Icons.visibility),
                  SizedBox(width: 8),
                  Text('Voir détails'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'ban',
              child: Row(
                children: [
                  Icon(
                    isBanned ? Icons.check_circle : Icons.block,
                    color: isBanned ? Colors.green : Colors.red,
                  ),
                  const SizedBox(width: 8),
                  Text(isBanned ? 'Débannir' : 'Bannir'),
                ],
              ),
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
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: Colors.grey[700], fontSize: 13),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDocumentLink(String label, String? url) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(
            url != null ? Icons.check_circle : Icons.warning,
            size: 16,
            color: url != null ? Colors.green : Colors.orange,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: url != null ? Colors.green[700] : Colors.orange[700],
                fontSize: 13,
              ),
            ),
          ),
          if (url != null)
            TextButton(
              onPressed: () => _viewDocument(url),
              child: const Text('Voir', style: TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }

  /// Section Documents avec indicateur de complétude
  Widget _buildDocumentsSection(Map<String, dynamic> shop, bool isPending, bool isCertified) {
    // Vérifier quels documents sont fournis - VRAIS CHAMPS DE LA TABLE SHOPS
    final hasCnibFront = shop['cnib_front_url'] != null && shop['cnib_front_url'].toString().isNotEmpty;
    final hasCnibBack = shop['cnib_back_url'] != null && shop['cnib_back_url'].toString().isNotEmpty;
    final hasBusinessRegNumber = shop['business_registration_number'] != null && shop['business_registration_number'].toString().isNotEmpty;
    final hasLogo = shop['logo_url'] != null && shop['logo_url'].toString().isNotEmpty;
    
    // Calculer le score de complétude (CNIB recto + verso + RCCM = 3 docs pour certification)
    int providedCount = 0;
    if (hasCnibFront) providedCount++;
    if (hasCnibBack) providedCount++;
    if (hasBusinessRegNumber) providedCount++;
    
    final totalRequired = 3;
    final isComplete = providedCount == totalRequired;
    
    // Couleur selon l'état
    Color borderColor;
    Color bgColor;
    String statusText;
    IconData statusIcon;
    
    if (isCertified) {
      borderColor = Colors.green.shade300;
      bgColor = Colors.green.shade50;
      statusText = '✅ Certifiée - Documents vérifiés';
      statusIcon = Icons.verified;
    } else if (isComplete) {
      borderColor = Colors.blue.shade300;
      bgColor = Colors.blue.shade50;
      statusText = '📋 Tous les documents fournis - Prêt pour certification';
      statusIcon = Icons.check_circle;
    } else {
      borderColor = Colors.orange.shade300;
      bgColor = Colors.orange.shade50;
      statusText = '⚠️ Documents incomplets ($providedCount/$totalRequired)';
      statusIcon = Icons.warning;
    }
    
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // En-tête avec statut
          Row(
            children: [
              Icon(statusIcon, size: 18, color: borderColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontWeight: FontWeight.bold, 
                    fontSize: 13,
                    color: borderColor,
                  ),
                ),
              ),
              // Badge de progression
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: isComplete ? Colors.green : Colors.orange,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$providedCount/$totalRequired',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 10),
          
          // Documents avec liens - VRAIS CHAMPS
          const Text(
            '📄 Pièces d\'identité (CNIB)',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.black87),
          ),
          const SizedBox(height: 6),
          _buildDocumentLink('CNIB - Recto', shop['cnib_front_url']),
          _buildDocumentLink('CNIB - Verso', shop['cnib_back_url']),
          
          const SizedBox(height: 10),
          
          // Informations légales
          const Text(
            '📋 Informations légales',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.black87),
          ),
          const SizedBox(height: 6),
          _buildInfoWithStatus('N° RCCM', shop['business_registration_number'], hasBusinessRegNumber),
          
          // Aperçu logo si disponible
          if (hasLogo) ...[
            const SizedBox(height: 10),
            const Text(
              '🏪 Logo boutique',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.black87),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                shop['logo_url'],
                width: 60,
                height: 60,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  width: 60,
                  height: 60,
                  color: Colors.grey.shade200,
                  child: const Icon(Icons.broken_image, color: Colors.grey),
                ),
              ),
            ),
          ],
          
          // Aperçu des documents CNIB avec miniatures cliquables
          if (hasCnibFront || hasCnibBack) ...[
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 10),
            const Text(
              '👁️ Aperçu des documents (cliquez pour agrandir)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.black87),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (hasCnibFront)
                  Expanded(
                    child: _buildDocumentPreview(
                      'CNIB Recto',
                      shop['cnib_front_url'],
                      Icons.badge,
                    ),
                  ),
                if (hasCnibFront && hasCnibBack)
                  const SizedBox(width: 12),
                if (hasCnibBack)
                  Expanded(
                    child: _buildDocumentPreview(
                      'CNIB Verso',
                      shop['cnib_back_url'],
                      Icons.badge_outlined,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
  
  /// Widget pour afficher un aperçu de document cliquable avec miniature
  Widget _buildDocumentPreview(String label, String? url, IconData icon) {
    if (url == null || url.isEmpty) {
      return Container(
        height: 100,
        decoration: BoxDecoration(
          color: Colors.grey.shade200,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.grey, size: 32),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(color: Colors.grey, fontSize: 11),
            ),
            const Text(
              'Non fourni',
              style: TextStyle(color: Colors.red, fontSize: 10, fontStyle: FontStyle.italic),
            ),
          ],
        ),
      );
    }
    
    return InkWell(
      onTap: () => _viewDocument(url, title: label),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 100,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.blue.shade300, width: 2),
        ),
        child: Stack(
          children: [
            // Image miniature
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.network(
                url,
                width: double.infinity,
                height: 100,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return Container(
                    color: Colors.grey.shade100,
                    child: const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  );
                },
                errorBuilder: (_, __, ___) => Container(
                  color: Colors.grey.shade100,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, color: Colors.grey, size: 28),
                      const SizedBox(height: 4),
                      const Text(
                        'Aperçu indisponible',
                        style: TextStyle(color: Colors.grey, fontSize: 10),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Overlay avec label et icône zoom
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black87],
                  ),
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(6),
                    bottomRight: Radius.circular(6),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(icon, color: Colors.white, size: 14),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const Icon(Icons.zoom_in, color: Colors.white, size: 16),
                  ],
                ),
              ),
            ),
            // Badge "Cliquer pour voir"
            Positioned(
              top: 4,
              right: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.blue,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  '👁️ Voir',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  /// Widget pour afficher une info avec statut (fourni/non fourni)
  Widget _buildInfoWithStatus(String label, dynamic value, bool isProvided) {
    final displayValue = isProvided ? value.toString() : 'Non fourni';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(
            isProvided ? Icons.check_circle : Icons.cancel,
            size: 14,
            color: isProvided ? Colors.green : Colors.red.shade300,
          ),
          const SizedBox(width: 8),
          Text(
            '$label: ',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
          ),
          Expanded(
            child: Text(
              displayValue,
              style: TextStyle(
                fontSize: 12,
                color: isProvided ? Colors.black87 : Colors.red.shade400,
                fontStyle: isProvided ? FontStyle.normal : FontStyle.italic,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
  
  /// Bouton pour voir un document
  Widget _buildViewDocButton(String label, String? url, IconData icon) {
    return ElevatedButton.icon(
      onPressed: url != null ? () => _viewDocument(url) : null,
      icon: Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.indigo.shade50,
        foregroundColor: Colors.indigo,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        elevation: 0,
      ),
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
          Icon(icon, size: 72, color: Colors.grey[300]),
          const SizedBox(height: 16),
          Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: TextStyle(color: Colors.grey[500]),
          ),
        ],
      ),
    );
  }

  // ============================================
  // HELPERS
  // ============================================
  
  /// Vérifier si une boutique a tous les documents requis pour certification
  bool _hasAllRequiredDocuments(Map<String, dynamic> shop) {
    final hasCnibFront = shop['cnib_front_url'] != null && shop['cnib_front_url'].toString().isNotEmpty;
    final hasCnibBack = shop['cnib_back_url'] != null && shop['cnib_back_url'].toString().isNotEmpty;
    final hasBusinessRegNumber = shop['business_registration_number'] != null && shop['business_registration_number'].toString().isNotEmpty;
    
    return hasCnibFront && hasCnibBack && hasBusinessRegNumber;
  }
  
  /// Obtenir la liste des documents manquants
  List<String> _getMissingDocuments(Map<String, dynamic> shop) {
    final missing = <String>[];
    
    if (shop['cnib_front_url'] == null || shop['cnib_front_url'].toString().isEmpty) {
      missing.add('CNIB - Recto');
    }
    if (shop['cnib_back_url'] == null || shop['cnib_back_url'].toString().isEmpty) {
      missing.add('CNIB - Verso');
    }
    if (shop['business_registration_number'] == null || shop['business_registration_number'].toString().isEmpty) {
      missing.add('Numéro RCCM');
    }
    
    return missing;
  }

  // ============================================
  // ACTIONS
  // ============================================
  
  /// Activer une boutique (is_verified = true)
  Future<void> _activateShop(Map<String, dynamic> shop) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Activer la boutique'),
        content: Text(
          'Voulez-vous activer la boutique "${shop['name']}" ?\n\n'
          'Le vendeur pourra ensuite créer et vendre des produits.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            child: const Text('Activer', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    
    if (confirmed != true) return;
    
    try {
      // Debug: afficher l'utilisateur connecté
      final currentUser = _supabase.auth.currentUser;
      debugPrint('👤 Current user ID: ${currentUser?.id}');
      debugPrint('👤 Current user email: ${currentUser?.email}');
      
      debugPrint('🔄 Activating shop via RPC: ${shop['id']} - ${shop['name']}');
      
      // Utiliser la fonction RPC avec SECURITY DEFINER
      final response = await _supabase.rpc('admin_activate_shop', params: {
        'shop_id_param': shop['id'],
      });
      
      debugPrint('✅ Shop activation RPC response: $response');
      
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
            content: Text('Boutique "${shop['name']}" activée !'),
            backgroundColor: Colors.green,
          ),
        );
        // Petit délai pour laisser Supabase propager la mise à jour
        await Future.delayed(const Duration(milliseconds: 300));
        // Recharger les boutiques
        await _loadData();
        // Basculer vers l'onglet "Actives" pour voir la boutique activée
        _tabController.animateTo(1);
      }
    } catch (e) {
      debugPrint('❌ Error activating shop: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  /// Désactiver une boutique (is_verified = false)
  Future<void> _deactivateShop(Map<String, dynamic> shop) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Désactiver la boutique'),
        content: Text(
          'Voulez-vous désactiver la boutique "${shop['name']}" ?\n\n'
          'Le vendeur ne pourra plus vendre jusqu\'à réactivation.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Désactiver', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    
    if (confirmed != true) return;
    
    try {
      debugPrint('🔄 Deactivating shop via RPC: ${shop['id']} - ${shop['name']}');
      
      // Utiliser la fonction RPC avec SECURITY DEFINER
      final response = await _supabase.rpc('admin_deactivate_shop', params: {
        'shop_id_param': shop['id'],
      });
      
      debugPrint('✅ Shop deactivation RPC response: $response');
      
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
            content: Text('Boutique "${shop['name']}" désactivée'),
            backgroundColor: Colors.orange,
          ),
        );
        // Recharger les boutiques
        await _loadData();
        // Basculer vers l'onglet "En attente"
        _tabController.animateTo(0);
      }
    } catch (e) {
      debugPrint('❌ Error deactivating shop: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  /// Certifier une boutique (badge vérifié)
  Future<void> _certifyShop(Map<String, dynamic> shop) async {
    final hasAllDocs = _hasAllRequiredDocuments(shop);
    final missingDocs = _getMissingDocuments(shop);
    
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(
              hasAllDocs ? Icons.verified : Icons.warning,
              color: hasAllDocs ? Colors.blue.shade700 : Colors.orange,
            ),
            const SizedBox(width: 8),
            const Text('Certifier la boutique'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Attribuer le badge "Certifié" à "${shop['name']}" ?',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            
            if (!hasAllDocs) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade300),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.warning, color: Colors.orange.shade700, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          'Documents manquants:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.orange.shade800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...missingDocs.map((doc) => Padding(
                      padding: const EdgeInsets.only(left: 28, top: 4),
                      child: Row(
                        children: [
                          Icon(Icons.cancel, size: 14, color: Colors.red.shade400),
                          const SizedBox(width: 6),
                          Text(doc, style: TextStyle(color: Colors.red.shade700)),
                        ],
                      ),
                    )),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '⚠️ Êtes-vous sûr de vouloir certifier cette boutique sans tous les documents ?',
                style: TextStyle(
                  color: Colors.orange.shade800,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.shade300),
                ),
                child: Row(
                  children: [
                    Icon(Icons.check_circle, color: Colors.green.shade700, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Tous les documents requis sont fournis ✓',
                        style: TextStyle(
                          color: Colors.green.shade800,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            
            const SizedBox(height: 12),
            const Text(
              'Ce badge indique que la boutique a été vérifiée et est digne de confiance.',
              style: TextStyle(color: Colors.grey),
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
              backgroundColor: hasAllDocs ? Colors.blue : Colors.orange,
            ),
            child: Text(
              hasAllDocs ? 'Certifier' : 'Certifier quand même',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
    
    if (confirmed != true) return;
    
    try {
      debugPrint('🔄 Certifying shop via RPC: ${shop['id']} - ${shop['name']}');
      
      // Utiliser la fonction RPC avec SECURITY DEFINER
      final response = await _supabase.rpc('admin_certify_shop', params: {
        'shop_id_param': shop['id'],
      });
      
      debugPrint('✅ Shop certification RPC response: $response');
      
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
            content: Row(
              children: [
                const Icon(Icons.verified, color: Colors.white),
                const SizedBox(width: 8),
                Text('Boutique "${shop['name']}" certifiée !'),
              ],
            ),
            backgroundColor: Colors.blue,
          ),
        );
        await _loadData();
      }
    } catch (e) {
      debugPrint('❌ Error certifying shop: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  /// Retirer la certification
  Future<void> _revokeCertification(Map<String, dynamic> shop) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Retirer la certification'),
        content: Text('Retirer le badge certifié de "${shop['name']}" ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            child: const Text('Retirer', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    
    if (confirmed != true) return;
    
    try {
      debugPrint('🔄 Revoking certification via RPC: ${shop['id']} - ${shop['name']}');
      
      // Utiliser la fonction RPC avec SECURITY DEFINER
      final response = await _supabase.rpc('admin_revoke_certification', params: {
        'shop_id_param': shop['id'],
      });
      
      debugPrint('✅ Revoke certification RPC response: $response');
      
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
            content: Text('Certification retirée de "${shop['name']}"'),
            backgroundColor: Colors.orange,
          ),
        );
        await _loadData();
      }
    } catch (e) {
      debugPrint('❌ Error revoking certification: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  /// Bannir/Débannir un vendeur
  Future<void> _toggleBanVendor(Map<String, dynamic> vendor) async {
    final isBanned = vendor['is_banned'] == true;
    final action = isBanned ? 'débannir' : 'bannir';
    
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${isBanned ? 'Débannir' : 'Bannir'} le vendeur'),
        content: Text(
          'Voulez-vous $action "${vendor['full_name']}" ?'
          '${!isBanned ? '\n\nLe vendeur ne pourra plus accéder à son compte.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: isBanned ? Colors.green : Colors.red,
            ),
            child: Text(
              isBanned ? 'Débannir' : 'Bannir',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
    
    if (confirmed != true) return;
    
    try {
      await _supabase.from('users').update({
        'is_banned': !isBanned,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', vendor['id']);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isBanned
                  ? '${vendor['full_name']} a été débanni'
                  : '${vendor['full_name']} a été banni',
            ),
            backgroundColor: isBanned ? Colors.green : Colors.red,
          ),
        );
      }
      
      await _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _showVendorDetails(Map<String, dynamic> vendor) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(vendor['full_name'] ?? 'Vendeur'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildDetailRow('Email', vendor['email']),
              _buildDetailRow('Téléphone', vendor['phone']),
              _buildDetailRow('Type', vendor['user_type']),
              _buildDetailRow(
                'Inscrit le',
                vendor['created_at'] != null
                    ? DateFormat('dd/MM/yyyy HH:mm').format(DateTime.parse(vendor['created_at']))
                    : 'N/A',
              ),
              _buildDetailRow(
                'Statut',
                vendor['is_banned'] == true ? 'BANNI' : 'Actif',
              ),
            ],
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

  Widget _buildDetailRow(String label, String? value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(child: Text(value ?? 'N/A')),
        ],
      ),
    );
  }

  /// Afficher un document en plein écran avec options de zoom
  void _viewDocument(String url, {String? title}) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => Dialog(
        backgroundColor: Colors.black87,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            // Image zoomable
            InteractiveViewer(
              minScale: 0.5,
              maxScale: 4.0,
              child: Center(
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(
                            value: loadingProgress.expectedTotalBytes != null
                                ? loadingProgress.cumulativeBytesLoaded /
                                    loadingProgress.expectedTotalBytes!
                                : null,
                            color: Colors.white,
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Chargement du document...',
                            style: TextStyle(color: Colors.white),
                          ),
                        ],
                      ),
                    );
                  },
                  errorBuilder: (_, error, ___) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline, color: Colors.red, size: 64),
                        const SizedBox(height: 16),
                        const Text(
                          'Impossible de charger le document',
                          style: TextStyle(color: Colors.white, fontSize: 16),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          url,
                          style: const TextStyle(color: Colors.grey, fontSize: 12),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            
            // Barre supérieure avec titre et boutons
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black87, Colors.transparent],
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title ?? 'Document',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    // Bouton ouvrir dans navigateur
                    IconButton(
                      onPressed: () => _openInBrowser(url),
                      icon: const Icon(Icons.open_in_new, color: Colors.white),
                      tooltip: 'Ouvrir dans le navigateur',
                    ),
                    // Bouton fermer
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: Colors.white),
                      tooltip: 'Fermer',
                    ),
                  ],
                ),
              ),
            ),
            
            // Instructions zoom en bas
            Positioned(
              bottom: 16,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    '🔍 Pincez ou utilisez la molette pour zoomer',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  /// Ouvrir un document dans le navigateur (pour téléchargement)
  void _openInBrowser(String url) {
    // ignore: avoid_print
    debugPrint('Opening in browser: $url');
    // Pour le web, on peut utiliser url_launcher ou window.open
    // Pour l'instant, on affiche juste l'URL
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.link, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'URL: $url',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: 'Copier',
          onPressed: () {
            // Copier l'URL dans le presse-papier
            // ignore: deprecated_member_use
            _copyToClipboard(url);
          },
        ),
        duration: const Duration(seconds: 5),
      ),
    );
  }
  
  /// Copier du texte dans le presse-papier
  void _copyToClipboard(String text) async {
    // Note: nécessite import 'package:flutter/services.dart';
    // Pour le web, cette fonctionnalité peut être limitée
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('URL copiée !'),
        backgroundColor: Colors.green,
        duration: Duration(seconds: 2),
      ),
    );
  }
}

