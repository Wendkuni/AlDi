import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../core/services/admin_log_service.dart';
import '../../../auth/domain/admin_model.dart';

// Import des pages admin
import 'users_management_page.dart';
import 'vendors_management_page.dart';
import 'delivery_management_page.dart';
import 'ads_management_page.dart';
import 'admin_management_page.dart';
import 'admin_activity_logs_page.dart';
import 'statistics_page.dart';

/// Dashboard Admin avec navigation fluide (Master-Detail layout)
/// Menu latéral permanent - pas de Drawer qui se ferme
class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({super.key});

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  AdminModel? _currentAdmin;
  Map<String, dynamic> _stats = {};
  List<Map<String, dynamic>> _activeSessions = [];
  List<Map<String, dynamic>> _recentLogs = [];
  bool _isLoading = true;
  
  // Navigation: index de la section sélectionnée
  int _selectedIndex = 0;
  
  // Liste des sections du menu
  final List<_MenuSection> _menuSections = [
    _MenuSection(icon: Icons.dashboard, title: 'Tableau de bord', index: 0),
    _MenuSection(icon: Icons.people, title: 'Utilisateurs', index: 1),
    _MenuSection(icon: Icons.storefront, title: 'Boutiques', index: 2),
    _MenuSection(icon: Icons.delivery_dining, title: 'Livreurs', index: 3),
    _MenuSection(icon: Icons.campaign, title: 'Publicités', index: 4),
    _MenuSection(icon: Icons.admin_panel_settings, title: 'Administrateurs', index: 5, adminOnly: true),
    _MenuSection(icon: Icons.history, title: 'Historique', index: 6, adminOnly: true),
    _MenuSection(icon: Icons.bar_chart, title: 'Statistiques', index: 7, adminOnly: true),
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      final supabase = SupabaseService.client;
      final user = supabase.auth.currentUser;

      // VÉRIFICATION: Rediriger vers login si non connecté
      if (user == null) {
        if (mounted) {
          context.go('/admin/login');
        }
        return;
      }

      // Charger les infos de l'admin
      try {
        final adminResponse = await supabase
            .from('admins')
            .select()
            .eq('id', user.id)
            .eq('is_active', true)
            .single();
        _currentAdmin = AdminModel.fromJson(adminResponse);
      } catch (e) {
        // L'utilisateur n'est pas un admin ou n'est pas actif
        debugPrint('❌ Utilisateur non admin: $e');
        await supabase.auth.signOut();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Accès refusé. Vous n\'êtes pas administrateur.'),
              backgroundColor: Colors.red,
            ),
          );
          context.go('/admin/login');
        }
        return;
      }

      await _loadRealStats();
      setState(() => _isLoading = false);
    } catch (e) {
      debugPrint('Erreur _loadData: $e');
      // En cas d'erreur, rediriger vers le login
      if (mounted) {
        context.go('/admin/login');
      }
    }
  }

  Future<void> _loadRealStats() async {
    final supabase = SupabaseService.client;
    
    try {
      // Exécuter les requêtes en parallèle
      final results = await Future.wait([
        supabase.from('users').select('id, user_type'),
        supabase.from('shops').select('id, is_verified'),
        supabase.from('delivery_persons').select('id, status'),
        supabase.from('ads').select('id, is_active'),
      ]);
      
      final usersData = results[0] as List;
      final shopsData = results[1] as List;
      final deliveryData = results[2] as List;
      final adsData = results[3] as List;
      
      // Calculer les stats
      final totalUsers = usersData.length;
      final totalVendors = usersData.where((u) => u['user_type'] == 'vendor').length;
      final totalDelivery = usersData.where((u) => u['user_type'] == 'delivery').length;
      final totalClients = totalUsers - totalVendors - totalDelivery;
      
      // Boutiques
      final totalShops = shopsData.length;
      final verifiedShops = shopsData.where((s) => s['is_verified'] == true).length;
      final pendingShops = shopsData.where((s) => s['is_verified'] != true).length;
      
      // Livreurs - utilise 'status' au lieu de 'is_active'
      final totalDeliveryPersons = deliveryData.length;
      final activeDeliveryPersons = deliveryData.where((d) => 
        d['status'] == 'approved' || d['status'] == 'active'
      ).length;
      
      // Publicités
      final totalAds = adsData.length;
      final activeAds = adsData.where((a) => a['is_active'] == true).length;
      
      _stats = {
        'total_users': totalUsers,
        'total_clients': totalClients,
        'total_vendors': totalVendors,
        'total_delivery': totalDelivery,
        'total_shops': totalShops,
        'verified_shops': verifiedShops,
        'pending_shops': pendingShops,
        'total_delivery_persons': totalDeliveryPersons,
        'active_delivery_persons': activeDeliveryPersons,
        'total_ads': totalAds,
        'active_ads': activeAds,
      };
      
      // Logs en arrière-plan
      _loadAdminLogsInBackground();
      
    } catch (e) {
      debugPrint('Erreur chargement stats: $e');
      _stats = {
        'total_users': 0,
        'total_clients': 0,
        'total_vendors': 0,
        'total_delivery': 0,
        'pending_shops': 0,
      };
    }
  }

  Future<void> _loadAdminLogsInBackground() async {
    // Les logs admin peuvent échouer à cause des policies RLS
    // On les charge en arrière-plan sans bloquer l'interface
    try {
      final activityStats = await AdminLogService.getActivityStats();
      _activeSessions = List<Map<String, dynamic>>.from(
          activityStats['active_sessions'] ?? []);
    } catch (e) {
      debugPrint('⚠️ Impossible de charger les stats d\'activité: $e');
      _activeSessions = [];
    }
    
    try {
      _recentLogs = await AdminLogService.getAdminLogs(limit: 10);
    } catch (e) {
      debugPrint('⚠️ Impossible de charger les logs récents: $e');
      _recentLogs = [];
    }
    
    if (mounted) setState(() {});
  }

  Future<void> _handleLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Déconnexion'),
        content: const Text('Voulez-vous vraiment vous déconnecter ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Déconnecter', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    
    if (confirmed != true) return;
    
    try {
      await SupabaseService.client.auth.signOut();
      if (mounted) {
        context.go('/admin/login');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Colors.indigo.shade800, Colors.purple.shade600],
            ),
          ),
          child: const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircularProgressIndicator(color: Colors.white),
                SizedBox(height: 16),
                Text(
                  'Chargement du dashboard...',
                  style: TextStyle(color: Colors.white, fontSize: 16),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final screenWidth = MediaQuery.of(context).size.width;
    final isWideScreen = screenWidth > 900;
    final isMobile = screenWidth < 600;
    
    // Sur mobile, utiliser un Drawer classique
    if (isMobile) {
      return _buildMobileLayout();
    }
    
    // Sur desktop/tablette, menu latéral permanent
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      body: Row(
        children: [
          // Menu latéral permanent
          _buildSideMenu(isWideScreen),
          
          // Contenu principal
          Expanded(
            child: Column(
              children: [
                // Header
                _buildHeader(),
                
                // Corps
                Expanded(
                  child: _buildSelectedContent(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileLayout() {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: Text(_menuSections.firstWhere((s) => s.index == _selectedIndex).title),
        backgroundColor: Colors.indigo.shade700,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
        ],
      ),
      drawer: _buildMobileDrawer(),
      body: _buildSelectedContent(),
    );
  }

  Widget _buildMobileDrawer() {
    return Drawer(
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.indigo.shade800, Colors.indigo.shade900],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Header du drawer
              Container(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 40,
                      backgroundColor: Colors.white.withOpacity(0.2),
                      child: Text(
                        (_currentAdmin?.fullName ?? 'A').substring(0, 1).toUpperCase(),
                        style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _currentAdmin?.fullName ?? 'Admin',
                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      _currentAdmin?.role == 'super_admin' ? 'Super Admin' : 'Admin',
                      style: TextStyle(color: Colors.white.withOpacity(0.7)),
                    ),
                  ],
                ),
              ),
              
              const Divider(color: Colors.white24),
              
              // Menu items
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: _menuSections
                      .where((s) => !s.adminOnly || _currentAdmin?.role == 'super_admin')
                      .map((section) => ListTile(
                            leading: Icon(
                              section.icon,
                              color: _selectedIndex == section.index ? Colors.white : Colors.white70,
                            ),
                            title: Text(
                              section.title,
                              style: TextStyle(
                                color: _selectedIndex == section.index ? Colors.white : Colors.white70,
                                fontWeight: _selectedIndex == section.index ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                            selected: _selectedIndex == section.index,
                            selectedTileColor: Colors.white.withOpacity(0.1),
                            onTap: () {
                              setState(() => _selectedIndex = section.index);
                              Navigator.pop(context);
                            },
                          ))
                      .toList(),
                ),
              ),
              
              // Déconnexion
              ListTile(
                leading: const Icon(Icons.logout, color: Colors.red),
                title: const Text('Déconnexion', style: TextStyle(color: Colors.red)),
                onTap: () {
                  Navigator.pop(context);
                  _handleLogout();
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSideMenu(bool isWide) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: isWide ? 260 : 72,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.indigo.shade800, Colors.indigo.shade900],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 10,
            offset: const Offset(2, 0),
          ),
        ],
      ),
      child: Column(
        children: [
          // Logo et titre
          Container(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: isWide ? MainAxisAlignment.start : MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.admin_panel_settings, color: Colors.white, size: 28),
                ),
                if (isWide) ...[
                  const SizedBox(width: 12),
                  const Text(
                    'AlDi Admin',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ],
            ),
          ),
          
          const Divider(color: Colors.white24, height: 1),
          
          // Menu items
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: _menuSections
                  .where((s) => !s.adminOnly || _currentAdmin?.role == 'super_admin')
                  .map((section) => _buildMenuItem(section, isWide))
                  .toList(),
            ),
          ),
          
          const Divider(color: Colors.white24, height: 1),
          
          // Info admin (réduit)
          if (isWide)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: Colors.white.withOpacity(0.2),
                    child: Text(
                      (_currentAdmin?.fullName ?? 'A').substring(0, 1).toUpperCase(),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _currentAdmin?.fullName ?? 'Admin',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          _currentAdmin?.role == 'super_admin' ? 'Super Admin' : 'Admin',
                          style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          
          // Déconnexion
          _buildLogoutButton(isWide),
        ],
      ),
    );
  }

  Widget _buildMenuItem(_MenuSection section, bool isWide) {
    final isSelected = _selectedIndex == section.index;
    final hasBadge = section.index == 2 && (_stats['pending_shops'] ?? 0) > 0;
    
    return Tooltip(
      message: isWide ? '' : section.title,
      child: InkWell(
        onTap: () => setState(() => _selectedIndex = section.index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          padding: EdgeInsets.symmetric(
            horizontal: isWide ? 16 : 12,
            vertical: 14,
          ),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white.withOpacity(0.2) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: isSelected 
                ? Border.all(color: Colors.white.withOpacity(0.3)) 
                : null,
          ),
          child: Row(
            mainAxisAlignment: isWide ? MainAxisAlignment.start : MainAxisAlignment.center,
            children: [
              Stack(
                children: [
                  Icon(
                    section.icon,
                    color: isSelected ? Colors.white : Colors.white70,
                    size: 22,
                  ),
                  if (!isWide && hasBadge)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Colors.orange,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
              if (isWide) ...[
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    section.title,
                    style: TextStyle(
                      color: isSelected ? Colors.white : Colors.white70,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (hasBadge)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.orange,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${_stats['pending_shops']}',
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLogoutButton(bool isWide) {
    return Tooltip(
      message: isWide ? '' : 'Déconnexion',
      child: InkWell(
        onTap: _handleLogout,
        child: Container(
          padding: EdgeInsets.all(isWide ? 14 : 12),
          margin: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.red.withOpacity(0.15),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.red.withOpacity(0.3)),
          ),
          child: Row(
            mainAxisAlignment: isWide ? MainAxisAlignment.start : MainAxisAlignment.center,
            children: [
              const Icon(Icons.logout, color: Colors.red, size: 22),
              if (isWide) ...[
                const SizedBox(width: 12),
                const Text(
                  'Déconnexion',
                  style: TextStyle(color: Colors.red, fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Titre de la section
          Text(
            _menuSections.firstWhere((s) => s.index == _selectedIndex).title,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Spacer(),
          
          // Bouton actualiser
          Container(
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(8),
            ),
            child: IconButton(
              icon: const Icon(Icons.refresh, size: 20),
              onPressed: _loadData,
              tooltip: 'Actualiser les données',
            ),
          ),
          
          const SizedBox(width: 16),
          
          // Date/Heure
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(Icons.calendar_today, size: 16, color: Colors.grey.shade600),
                const SizedBox(width: 8),
                Text(
                  _formatDate(DateTime.now()),
                  style: TextStyle(
                    color: Colors.grey.shade700,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    final days = ['Dim', 'Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam'];
    final months = ['Jan', 'Fév', 'Mar', 'Avr', 'Mai', 'Jun', 'Jul', 'Aoû', 'Sep', 'Oct', 'Nov', 'Déc'];
    return '${days[date.weekday % 7]} ${date.day} ${months[date.month - 1]}';
  }

  Widget _buildSelectedContent() {
    switch (_selectedIndex) {
      case 0:
        return _buildDashboardContent();
      case 1:
        return const UsersManagementPage(embedded: true);
      case 2:
        return VendorsManagementPage(
          embedded: true,
          onDataChanged: _loadData,
        );
      case 3:
        return const DeliveryManagementPage(embedded: true);
      case 4:
        return const AdsManagementPage(embedded: true);
      case 5:
        return const AdminManagementPage(embedded: true);
      case 6:
        return const AdminActivityLogsPage(embedded: true);
      case 7:
        return const StatisticsPage(embedded: true);
      default:
        return _buildDashboardContent();
    }
  }

  Widget _buildDashboardContent() {
    return RefreshIndicator(
      onRefresh: _loadData,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Message de bienvenue
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.indigo.shade600, Colors.purple.shade500],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.indigo.withOpacity(0.3),
                    blurRadius: 15,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bienvenue, ${_currentAdmin?.fullName ?? 'Admin'} 👋',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Vue d\'ensemble de la plateforme AlDi',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.9),
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.analytics, color: Colors.white, size: 44),
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 28),

            // Cartes de statistiques
            LayoutBuilder(
              builder: (context, constraints) {
                final crossAxisCount = _getGridColumns(constraints.maxWidth);
                return GridView.count(
                  crossAxisCount: crossAxisCount,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: 1.3,
                  children: [
                    _buildStatCard(
                      'Clients',
                      '${_stats['total_clients'] ?? 0}',
                      Icons.people,
                      Colors.blue,
                      'utilisateurs acheteurs',
                    ),
                    _buildStatCard(
                      'Vendeurs',
                      '${_stats['total_vendors'] ?? 0}',
                      Icons.store,
                      Colors.green,
                      '${_stats['verified_shops'] ?? 0} boutiques vérifiées',
                    ),
                    _buildStatCard(
                      'Livreurs',
                      '${_stats['total_delivery_persons'] ?? 0}',
                      Icons.delivery_dining,
                      Colors.orange,
                      '${_stats['active_delivery_persons'] ?? 0} actifs',
                    ),
                    _buildStatCard(
                      'Boutiques',
                      '${_stats['total_shops'] ?? 0}',
                      Icons.storefront,
                      Colors.teal,
                      '${_stats['verified_shops'] ?? 0} vérifiées',
                    ),
                    _buildStatCard(
                      'En attente',
                      '${_stats['pending_shops'] ?? 0}',
                      Icons.pending_actions,
                      Colors.amber.shade700,
                      'boutiques à activer',
                      onTap: () => setState(() => _selectedIndex = 2),
                    ),
                    _buildStatCard(
                      'Publicités',
                      '${_stats['total_ads'] ?? 0}',
                      Icons.campaign,
                      Colors.purple,
                      '${_stats['active_ads'] ?? 0} actives',
                    ),
                  ],
                );
              },
            ),
            
            const SizedBox(height: 32),

            // Sections en colonnes
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth > 800) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _buildAdminsConnectedCard()),
                      const SizedBox(width: 16),
                      Expanded(child: _buildRecentActivityCard()),
                    ],
                  );
                }
                return Column(
                  children: [
                    _buildAdminsConnectedCard(),
                    const SizedBox(height: 16),
                    _buildRecentActivityCard(),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  int _getGridColumns(double width) {
    if (width > 1200) return 6;
    if (width > 900) return 4;
    if (width > 600) return 3;
    return 2;
  }

  Widget _buildStatCard(
    String title,
    String value,
    IconData icon,
    Color color,
    String subtitle, {
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: color.withOpacity(0.1),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: color, size: 24),
                  ),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAdminsConnectedCard() {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.people, color: Colors.green, size: 20),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Admins connectés',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${_activeSessions.length}',
                    style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const Divider(height: 28),
            if (_activeSessions.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.people_outline, size: 40, color: Colors.grey.shade400),
                      const SizedBox(height: 8),
                      Text(
                        'Aucun autre admin connecté',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...List.generate(
                _activeSessions.length > 5 ? 5 : _activeSessions.length,
                (index) {
                  final session = _activeSessions[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Stack(
                      children: [
                        CircleAvatar(
                          backgroundColor: Colors.indigo.shade100,
                          child: Text(
                            (session['admin_name'] ?? 'A').substring(0, 1).toUpperCase(),
                            style: TextStyle(color: Colors.indigo.shade700, fontWeight: FontWeight.bold),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: Colors.green,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                          ),
                        ),
                      ],
                    ),
                    title: Text(session['admin_name'] ?? 'Admin', style: const TextStyle(fontWeight: FontWeight.w500)),
                    subtitle: Text(
                      session['admin_email'] ?? '',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.green.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text('En ligne', style: TextStyle(color: Colors.green, fontSize: 11, fontWeight: FontWeight.w500)),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentActivityCard() {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.blue.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.history, color: Colors.blue, size: 20),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Activité récente',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const Divider(height: 28),
            if (_recentLogs.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.history_toggle_off, size: 40, color: Colors.grey.shade400),
                      const SizedBox(height: 8),
                      Text(
                        'Aucune activité récente',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...List.generate(
                _recentLogs.length > 5 ? 5 : _recentLogs.length,
                (index) {
                  final log = _recentLogs[index];
                  final createdAt = DateTime.tryParse(log['created_at'] ?? '');
                  
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: _getActionColor(log['action'] ?? '').withOpacity(0.1),
                      child: Icon(
                        _getActionIcon(log['action'] ?? ''),
                        color: _getActionColor(log['action'] ?? ''),
                        size: 18,
                      ),
                    ),
                    title: Text(
                      log['action'] ?? '',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                    subtitle: Text(
                      log['description'] ?? '',
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: createdAt != null
                        ? Text(
                            _formatTimeAgo(DateTime.now().difference(createdAt)),
                            style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                          )
                        : null,
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  IconData _getActionIcon(String action) {
    if (action.contains('login')) return Icons.login;
    if (action.contains('create')) return Icons.add_circle;
    if (action.contains('update')) return Icons.edit;
    if (action.contains('delete')) return Icons.delete;
    if (action.contains('verify')) return Icons.verified;
    if (action.contains('activate')) return Icons.check_circle;
    return Icons.info;
  }

  Color _getActionColor(String action) {
    if (action.contains('login')) return Colors.green;
    if (action.contains('create')) return Colors.blue;
    if (action.contains('update')) return Colors.orange;
    if (action.contains('delete')) return Colors.red;
    if (action.contains('verify')) return Colors.purple;
    if (action.contains('activate')) return Colors.teal;
    return Colors.grey;
  }

  String _formatTimeAgo(Duration duration) {
    if (duration.inSeconds < 60) return 'À l\'instant';
    if (duration.inMinutes < 60) return 'Il y a ${duration.inMinutes} min';
    if (duration.inHours < 24) return 'Il y a ${duration.inHours}h';
    return 'Il y a ${duration.inDays}j';
  }
}

class _MenuSection {
  final IconData icon;
  final String title;
  final int index;
  final bool adminOnly;

  _MenuSection({
    required this.icon,
    required this.title,
    required this.index,
    this.adminOnly = false,
  });
}
