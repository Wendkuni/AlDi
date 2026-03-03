import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/services/ads_service.dart';

/// Page de gestion des publicités pour l'admin
/// Système simplifié : l'admin crée les pubs directement (pas de demandes)
class AdsManagementPage extends StatefulWidget {
  final bool embedded;
  
  const AdsManagementPage({super.key, this.embedded = false});

  @override
  State<AdsManagementPage> createState() => _AdsManagementPageState();
}

class _AdsManagementPageState extends State<AdsManagementPage>
    with SingleTickerProviderStateMixin {
  final _adsService = AdsService();
  late TabController _tabController;

  List<Map<String, dynamic>> _ads = [];
  Map<String, dynamic> _stats = {};
  bool _isLoading = true;
  String _statusFilter = 'all';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    final results = await Future.wait([
      _adsService.getAllAds(status: _statusFilter),
      _adsService.getAdsStats(),
    ]);

    if (mounted) {
      setState(() {
        _ads = results[0] as List<Map<String, dynamic>>;
        _stats = results[1] as Map<String, dynamic>;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabBar = TabBar(
      controller: _tabController,
      labelColor: widget.embedded ? Colors.deepPurple : Colors.white,
      unselectedLabelColor: widget.embedded ? Colors.grey : Colors.white70,
      indicatorColor: widget.embedded ? Colors.deepPurple : Colors.white,
      tabs: [
        Tab(
          icon: const Icon(Icons.campaign),
          text: 'Bannières (${_ads.length})',
        ),
        const Tab(icon: Icon(Icons.bar_chart), text: 'Statistiques'),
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
                  children: [_buildAdsTab(), _buildStatsTab()],
                ),
        ),
      ],
    );
    
    if (widget.embedded) {
      return Stack(
        children: [
          body,
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
              onPressed: _showCreateAdDialog,
              backgroundColor: Colors.deepPurple,
              icon: const Icon(Icons.add_photo_alternate),
              label: const Text('Nouvelle bannière'),
            ),
          ),
        ],
      );
    }
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestion des Publicités'),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        bottom: tabBar,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
            tooltip: 'Actualiser',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateAdDialog,
        backgroundColor: Colors.deepPurple,
        icon: const Icon(Icons.add_photo_alternate),
        label: const Text('Nouvelle bannière'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [_buildAdsTab(), _buildStatsTab()],
            ),
    );
  }

  // ============================================
  // TAB 1: LISTE DES BANNIÈRES
  // ============================================
  Widget _buildAdsTab() {
    return Column(
      children: [
        // Filtres
        Container(
          padding: const EdgeInsets.all(12),
          color: Colors.grey[100],
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildFilterChip('Toutes', 'all'),
                const SizedBox(width: 8),
                _buildFilterChip('Actives', 'active'),
                const SizedBox(width: 8),
                _buildFilterChip('Inactives', 'pending'),
                const SizedBox(width: 8),
                _buildFilterChip('Expirées', 'expired'),
              ],
            ),
          ),
        ),
        // Informations
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.blue.shade50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.blue.shade200),
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline, color: Colors.blue.shade700),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Format recommandé : Bannière 1200x400px (ratio 3:1)',
                  style: TextStyle(color: Colors.blue.shade700, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
        // Liste
        Expanded(
          child: _ads.isEmpty
              ? _buildEmptyState()
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _ads.length,
                    itemBuilder: (context, index) => _buildAdCard(_ads[index]),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final isSelected = _statusFilter == value;
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        setState(() => _statusFilter = value);
        _loadData();
      },
      selectedColor: Colors.deepPurple.shade100,
      checkmarkColor: Colors.deepPurple,
    );
  }

  Widget _buildAdCard(Map<String, dynamic> ad) {
    final isActive = ad['is_active'] == true;
    final isApproved = ad['is_approved'] == true;
    final endsAt = DateTime.tryParse(ad['ends_at'] ?? '');
    final isExpired = endsAt != null && endsAt.isBefore(DateTime.now());

    Color statusColor;
    String statusText;
    IconData statusIcon;

    if (isExpired) {
      statusColor = Colors.grey;
      statusText = 'Expirée';
      statusIcon = Icons.history;
    } else if (isActive && isApproved) {
      statusColor = Colors.green;
      statusText = 'Active';
      statusIcon = Icons.check_circle;
    } else {
      statusColor = Colors.orange;
      statusText = 'Inactive';
      statusIcon = Icons.pause_circle;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Bannière
          Stack(
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(12),
                ),
                child: ad['image_url'] != null
                    ? Image.network(
                        ad['image_url'],
                        height: 140,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _buildPlaceholderBanner(),
                      )
                    : _buildPlaceholderBanner(),
              ),
              // Badge status
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.2),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(statusIcon, size: 14, color: Colors.white),
                      const SizedBox(width: 4),
                      Text(
                        statusText,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Emplacement
              Positioned(
                bottom: 8,
                left: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    AdsService.getPlacementName(ad['placement'] ?? ''),
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ),
              ),
            ],
          ),
          // Infos
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Titre
                Text(
                  ad['title'] ?? 'Sans titre',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                // Annonceur
                Row(
                  children: [
                    const Icon(Icons.business, size: 16, color: Colors.grey),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        ad['advertiser_name'] ?? 'Annonceur inconnu',
                        style: TextStyle(color: Colors.grey[700]),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                // Contact
                if (ad['advertiser_phone'] != null)
                  Row(
                    children: [
                      const Icon(Icons.phone, size: 16, color: Colors.grey),
                      const SizedBox(width: 6),
                      Text(
                        ad['advertiser_phone'],
                        style: TextStyle(color: Colors.grey[600], fontSize: 13),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                // Dates
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.date_range, size: 16, color: Colors.grey[600]),
                      const SizedBox(width: 6),
                      Text(
                        '${_formatDate(ad['starts_at'])} → ${_formatDate(ad['ends_at'])}',
                        style: TextStyle(color: Colors.grey[700], fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Stats
                Row(
                  children: [
                    _buildStatChip(
                      Icons.visibility,
                      '${ad['impressions'] ?? 0} vues',
                    ),
                    const SizedBox(width: 12),
                    _buildStatChip(
                      Icons.touch_app,
                      '${ad['clicks'] ?? 0} clics',
                    ),
                    const Spacer(),
                    Text(
                      '${NumberFormat('#,###').format(ad['total_price'] ?? 0)} F',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.green,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                // Actions
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _toggleActiveStatus(ad),
                        icon: Icon(
                          isActive ? Icons.pause : Icons.play_arrow,
                          size: 18,
                        ),
                        label: Text(isActive ? 'Désactiver' : 'Activer'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: isActive
                              ? Colors.orange
                              : Colors.green,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: () => _showEditAdDialog(ad),
                      icon: const Icon(Icons.edit, color: Colors.blue),
                      tooltip: 'Modifier',
                    ),
                    IconButton(
                      onPressed: () => _confirmDeleteAd(ad),
                      icon: const Icon(Icons.delete, color: Colors.red),
                      tooltip: 'Supprimer',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlaceholderBanner() {
    return Container(
      height: 140,
      color: Colors.grey[200],
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.image, size: 48, color: Colors.grey[400]),
            const SizedBox(height: 4),
            Text('Bannière', style: TextStyle(color: Colors.grey[500])),
          ],
        ),
      ),
    );
  }

  Widget _buildStatChip(IconData icon, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.deepPurple.shade50,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.deepPurple),
          const SizedBox(width: 4),
          Text(
            value,
            style: const TextStyle(fontSize: 12, color: Colors.deepPurple),
          ),
        ],
      ),
    );
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null) return '-';
    final date = DateTime.tryParse(dateStr);
    if (date == null) return '-';
    return DateFormat('dd/MM/yy').format(date);
  }

  // ============================================
  // TAB 2: STATISTIQUES
  // ============================================
  Widget _buildStatsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cartes de stats principales
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.5,
            children: [
              _buildStatCard(
                'Total Bannières',
                '${_stats['total_ads'] ?? 0}',
                Icons.campaign,
                Colors.deepPurple,
              ),
              _buildStatCard(
                'Actives',
                '${_stats['active_ads'] ?? 0}',
                Icons.play_circle,
                Colors.green,
              ),
              _buildStatCard(
                'Inactives',
                '${_stats['pending_ads'] ?? 0}',
                Icons.pause_circle,
                Colors.orange,
              ),
              _buildStatCard(
                'Expirées',
                '${_stats['expired_ads'] ?? 0}',
                Icons.history,
                Colors.grey,
              ),
            ],
          ),
          const SizedBox(height: 24),
          // Stats de performance
          Card(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.analytics, color: Colors.deepPurple),
                      const SizedBox(width: 8),
                      const Text(
                        'Performance globale',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  _buildStatRow(
                    '👁️ Impressions totales',
                    '${NumberFormat('#,###').format(_stats['total_impressions'] ?? 0)}',
                  ),
                  _buildStatRow(
                    '👆 Clics totaux',
                    '${NumberFormat('#,###').format(_stats['total_clicks'] ?? 0)}',
                  ),
                  _buildStatRow(
                    '📊 Taux de clic (CTR)',
                    '${(_stats['ctr'] ?? 0).toStringAsFixed(2)}%',
                  ),
                  const Divider(height: 24),
                  _buildStatRow(
                    '💰 Revenus totaux',
                    '${NumberFormat('#,###').format(_stats['total_revenue'] ?? 0)} FCFA',
                    isHighlighted: true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          // Guide des emplacements
          Card(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.place, color: Colors.deepPurple),
                      const SizedBox(width: 8),
                      const Text(
                        'Emplacements disponibles',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  ...AdsService.availablePlacements.map(
                    (p) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey[50],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.deepPurple.shade100,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.ad_units,
                              color: Colors.deepPurple,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p['name'] ?? '',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  p['description'] ?? '',
                                  style: TextStyle(
                                    color: Colors.grey[600],
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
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

  Widget _buildStatCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              title,
              style: TextStyle(color: Colors.grey[600], fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatRow(
    String label,
    String value, {
    bool isHighlighted = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 14)),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: isHighlighted ? 20 : 14,
              color: isHighlighted ? Colors.green : Colors.deepPurple,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.deepPurple.shade50,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.add_photo_alternate,
              size: 64,
              color: Colors.deepPurple.shade300,
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Aucune bannière',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Créez votre première bannière publicitaire',
            style: TextStyle(color: Colors.grey[600]),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _showCreateAdDialog,
            icon: const Icon(Icons.add),
            label: const Text('Créer une bannière'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.deepPurple,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================
  // ACTIONS
  // ============================================

  Future<void> _toggleActiveStatus(Map<String, dynamic> ad) async {
    final newStatus = !(ad['is_active'] == true);
    final success = await _adsService.setActiveStatus(ad['id'], newStatus);
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            newStatus ? '✅ Bannière activée' : '⏸️ Bannière désactivée',
          ),
          backgroundColor: newStatus ? Colors.green : Colors.orange,
        ),
      );
      _loadData();
    }
  }

  Future<void> _confirmDeleteAd(Map<String, dynamic> ad) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer la bannière ?'),
        content: Text(
          'Voulez-vous vraiment supprimer "${ad['title']}" ?\n\nCette action est irréversible.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await _adsService.deleteAd(ad['id']);
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🗑️ Bannière supprimée'),
            backgroundColor: Colors.red,
          ),
        );
        _loadData();
      }
    }
  }

  // ============================================
  // FORMULAIRE CRÉATION/MODIFICATION
  // ============================================

  void _showCreateAdDialog() {
    _showAdFormDialog(null);
  }

  void _showEditAdDialog(Map<String, dynamic> ad) {
    _showAdFormDialog(ad);
  }

  void _showAdFormDialog(Map<String, dynamic>? existingAd) {
    final isEditing = existingAd != null;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _AdFormSheet(
        existingAd: existingAd,
        onSaved: () {
          Navigator.pop(ctx);
          _loadData();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isEditing ? '✅ Bannière modifiée' : '✅ Bannière créée',
              ),
              backgroundColor: Colors.green,
            ),
          );
        },
      ),
    );
  }
}

// ============================================
// WIDGET FORMULAIRE SÉPARÉ
// ============================================
class _AdFormSheet extends StatefulWidget {
  final Map<String, dynamic>? existingAd;
  final VoidCallback onSaved;

  const _AdFormSheet({this.existingAd, required this.onSaved});

  @override
  State<_AdFormSheet> createState() => _AdFormSheetState();
}

class _AdFormSheetState extends State<_AdFormSheet> {
  final _adsService = AdsService();
  final _formKey = GlobalKey<FormState>();
  final _imagePicker = ImagePicker();

  late TextEditingController _titleController;
  late TextEditingController _descController;
  late TextEditingController _linkController;
  late TextEditingController _advertiserController;
  late TextEditingController _emailController;
  late TextEditingController _phoneController;
  late TextEditingController _priceController;

  String _selectedPlacement = 'home_banner';
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now().add(const Duration(days: 7));

  XFile? _selectedImage;
  String? _existingImageUrl;
  bool _isUploading = false;
  bool _isSaving = false;

  bool get isEditing => widget.existingAd != null;

  @override
  void initState() {
    super.initState();
    final ad = widget.existingAd;

    _titleController = TextEditingController(text: ad?['title'] ?? '');
    _descController = TextEditingController(text: ad?['description'] ?? '');
    _linkController = TextEditingController(text: ad?['link_url'] ?? '');
    _advertiserController = TextEditingController(
      text: ad?['advertiser_name'] ?? '',
    );
    _emailController = TextEditingController(
      text: ad?['advertiser_email'] ?? '',
    );
    _phoneController = TextEditingController(
      text: ad?['advertiser_phone'] ?? '',
    );
    _priceController = TextEditingController(
      text: (ad?['total_price'] ?? 0).toString(),
    );

    _selectedPlacement = ad?['placement'] ?? 'home_banner';
    _existingImageUrl = ad?['image_url'];

    if (ad?['starts_at'] != null) {
      _startDate = DateTime.parse(ad!['starts_at']);
    }
    if (ad?['ends_at'] != null) {
      _endDate = DateTime.parse(ad!['ends_at']);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _linkController.dispose();
    _advertiserController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 400,
        imageQuality: 85,
      );

      if (image != null) {
        setState(() {
          _selectedImage = image;
        });
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<String?> _uploadImage() async {
    if (_selectedImage == null) return _existingImageUrl;

    setState(() => _isUploading = true);

    try {
      final supabase = Supabase.instance.client;
      final fileName = 'ad_${DateTime.now().millisecondsSinceEpoch}.jpg';
      // Chemin direct dans le bucket, pas de sous-dossier 'ads/' dans le bucket 'ads'
      final path = fileName;

      final bytes = await _selectedImage!.readAsBytes();

      debugPrint('📤 Uploading ad image to bucket "ads", path: $path');
      
      await supabase.storage
          .from('ads')
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: true,
            ),
          );

      final url = supabase.storage.from('ads').getPublicUrl(path);
      debugPrint('✅ Ad image uploaded: $url');
      return url;
    } catch (e) {
      debugPrint('❌ Error uploading image: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erreur upload: $e'),
          backgroundColor: Colors.red,
        ),
      );
      return null;
    } finally {
      setState(() => _isUploading = false);
    }
  }

  Future<void> _saveAd() async {
    if (!_formKey.currentState!.validate()) return;

    // Vérifier qu'on a une image
    if (_selectedImage == null && _existingImageUrl == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez sélectionner une bannière'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      // Upload l'image si nouvelle
      String? imageUrl = _existingImageUrl;
      if (_selectedImage != null) {
        imageUrl = await _uploadImage();
        if (imageUrl == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Erreur lors de l\'upload de l\'image'),
              backgroundColor: Colors.red,
            ),
          );
          setState(() => _isSaving = false);
          return;
        }
      }

      final adData = {
        'title': _titleController.text.trim(),
        'description': _descController.text.trim(),
        'image_url': imageUrl,
        'link_url': _linkController.text.trim(),
        'advertiser_name': _advertiserController.text.trim(),
        'advertiser_email': _emailController.text.trim(),
        'advertiser_phone': _phoneController.text.trim(),
        'placement': _selectedPlacement,
        'starts_at': _startDate.toIso8601String(),
        'ends_at': _endDate.toIso8601String(),
        'total_price': double.tryParse(_priceController.text) ?? 0,
        'is_approved': true,
        'is_active': true,
      };

      bool success;
      if (isEditing) {
        success = await _adsService.updateAd(widget.existingAd!['id'], adData);
      } else {
        success = await _adsService.createAd(adData);
      }

      if (success) {
        widget.onSaved();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Erreur lors de la sauvegarde'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: Colors.deepPurple,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
                Expanded(
                  child: Text(
                    isEditing ? 'Modifier la bannière' : 'Nouvelle bannière',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(width: 48), // Pour centrer le titre
              ],
            ),
          ),
          // Form
          Expanded(
            child: Form(
              key: _formKey,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // SECTION: Image de bannière
                    const Text(
                      '🖼️ Bannière publicitaire',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Format recommandé : 1200 x 400 pixels (ratio 3:1)',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    const SizedBox(height: 12),

                    // Image picker
                    GestureDetector(
                      onTap: _isUploading ? null : _pickImage,
                      child: Container(
                        height: 160,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.grey[100],
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.deepPurple.shade200,
                            width: 2,
                            style: BorderStyle.solid,
                          ),
                        ),
                        child: _buildImagePreview(),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // SECTION: Informations
                    const Text(
                      '📝 Informations',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: _titleController,
                      decoration: const InputDecoration(
                        labelText: 'Titre de la publicité *',
                        prefixIcon: Icon(Icons.title),
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => v?.isEmpty == true ? 'Requis' : null,
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: _descController,
                      decoration: const InputDecoration(
                        labelText: 'Description (optionnel)',
                        prefixIcon: Icon(Icons.description),
                        border: OutlineInputBorder(),
                      ),
                      maxLines: 2,
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: _linkController,
                      decoration: const InputDecoration(
                        labelText: 'Lien de redirection (optionnel)',
                        prefixIcon: Icon(Icons.link),
                        hintText: 'https://...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // SECTION: Annonceur
                    const Text(
                      '👤 Annonceur',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: _advertiserController,
                      decoration: const InputDecoration(
                        labelText: 'Nom de l\'annonceur *',
                        prefixIcon: Icon(Icons.business),
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => v?.isEmpty == true ? 'Requis' : null,
                    ),
                    const SizedBox(height: 12),

                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _phoneController,
                            decoration: const InputDecoration(
                              labelText: 'Téléphone',
                              prefixIcon: Icon(Icons.phone),
                              border: OutlineInputBorder(),
                            ),
                            keyboardType: TextInputType.phone,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _emailController,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              prefixIcon: Icon(Icons.email),
                              border: OutlineInputBorder(),
                            ),
                            keyboardType: TextInputType.emailAddress,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // SECTION: Placement & Durée
                    const Text(
                      '📍 Emplacement & Durée',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),

                    DropdownButtonFormField<String>(
                      value: _selectedPlacement,
                      decoration: const InputDecoration(
                        labelText: 'Emplacement',
                        prefixIcon: Icon(Icons.place),
                        border: OutlineInputBorder(),
                      ),
                      items: AdsService.availablePlacements
                          .map(
                            (p) => DropdownMenuItem(
                              value: p['id'],
                              child: Text(p['name'] ?? ''),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _selectedPlacement = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),

                    Row(
                      children: [
                        Expanded(
                          child: _buildDateField(
                            'Début',
                            _startDate,
                            (date) => setState(() => _startDate = date),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildDateField(
                            'Fin',
                            _endDate,
                            (date) => setState(() => _endDate = date),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Durée calculée
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.deepPurple.shade50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.calendar_today,
                            color: Colors.deepPurple,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Durée : ${_endDate.difference(_startDate).inDays} jours',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.deepPurple,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // SECTION: Prix
                    const Text(
                      '💰 Tarification',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: _priceController,
                      decoration: const InputDecoration(
                        labelText: 'Prix total (FCFA)',
                        prefixIcon: Icon(Icons.monetization_on),
                        border: OutlineInputBorder(),
                        suffixText: 'FCFA',
                      ),
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ),
          // Footer avec bouton
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 10,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: SafeArea(
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: (_isSaving || _isUploading) ? null : _saveAd,
                  icon: _isSaving || _isUploading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation(Colors.white),
                          ),
                        )
                      : const Icon(Icons.save),
                  label: Text(
                    _isUploading
                        ? 'Upload en cours...'
                        : _isSaving
                        ? 'Enregistrement...'
                        : isEditing
                        ? 'Modifier la bannière'
                        : 'Créer la bannière',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepPurple,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImagePreview() {
    if (_isUploading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 8),
            Text('Upload en cours...'),
          ],
        ),
      );
    }

    // Image sélectionnée localement
    if (_selectedImage != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: kIsWeb
                ? Image.network(_selectedImage!.path, fit: BoxFit.cover)
                : Image.file(File(_selectedImage!.path), fit: BoxFit.cover),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                color: Colors.green,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check, color: Colors.white, size: 16),
            ),
          ),
          Positioned(
            bottom: 8,
            right: 8,
            child: ElevatedButton.icon(
              onPressed: _pickImage,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Changer'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.black54,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
            ),
          ),
        ],
      );
    }

    // Image existante (mode édition)
    if (_existingImageUrl != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.network(
              _existingImageUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _buildImagePlaceholder(),
            ),
          ),
          Positioned(
            bottom: 8,
            right: 8,
            child: ElevatedButton.icon(
              onPressed: _pickImage,
              icon: const Icon(Icons.edit, size: 16),
              label: const Text('Modifier'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.black54,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
            ),
          ),
        ],
      );
    }

    // Placeholder
    return _buildImagePlaceholder();
  }

  Widget _buildImagePlaceholder() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.add_photo_alternate,
          size: 48,
          color: Colors.deepPurple.shade300,
        ),
        const SizedBox(height: 8),
        const Text(
          'Cliquez pour sélectionner une bannière',
          style: TextStyle(color: Colors.grey),
        ),
        const SizedBox(height: 4),
        Text(
          '1200 x 400 px recommandé',
          style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
        ),
      ],
    );
  }

  Widget _buildDateField(
    String label,
    DateTime date,
    Function(DateTime) onChanged,
  ) {
    return InkWell(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: date,
          firstDate: DateTime.now().subtract(const Duration(days: 30)),
          lastDate: DateTime.now().add(const Duration(days: 365)),
        );
        if (picked != null) {
          onChanged(picked);
        }
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade400),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(Icons.calendar_today, size: 18, color: Colors.grey.shade600),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
                Text(
                  DateFormat('dd/MM/yyyy').format(date),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
