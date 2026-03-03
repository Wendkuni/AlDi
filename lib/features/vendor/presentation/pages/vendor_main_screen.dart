import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:async';
import '../../../../core/theme/app_theme.dart';
import 'vendor_dashboard_screen.dart';
import 'vendor_products_screen.dart';
import 'vendor_orders_screen.dart';
import 'vendor_profile_screen.dart';
import '../../../shared/presentation/pages/conversations_list_screen.dart';

/// Écran principal du vendeur avec navigation par onglets
/// Chaque vendeur = une boutique
class VendorMainScreen extends StatefulWidget {
  const VendorMainScreen({super.key});

  @override
  State<VendorMainScreen> createState() => _VendorMainScreenState();
}

class _VendorMainScreenState extends State<VendorMainScreen> with WidgetsBindingObserver {
  int _currentIndex = 0;
  final _supabase = Supabase.instance.client;
  
  // Compteurs pour les badges
  int _pendingOrdersCount = 0;
  int _unreadMessagesCount = 0;
  Timer? _badgeRefreshTimer;

  final List<Widget> _screens = [
    const VendorDashboardScreen(),
    const VendorProductsScreen(),
    const VendorOrdersScreen(),
    const ConversationsListScreen(),
    const VendorProfileScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadBadgeCounts();
    // Rafraîchir les badges toutes les 5 secondes
    _badgeRefreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _loadBadgeCounts();
    });
  }

  @override
  void dispose() {
    _badgeRefreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Rafraîchir les badges quand l'app revient au premier plan
    if (state == AppLifecycleState.resumed) {
      _loadBadgeCounts();
    }
  }

  Future<void> _loadBadgeCounts() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      // Compter les commandes en attente
      final pendingOrders = await _supabase
          .from('orders')
          .select('id')
          .eq('vendor_id', userId)
          .eq('status', 'pending')
          .count();

      // Compter les messages non lus (messages reçus par le vendeur)
      // D'abord récupérer les conversations où le vendeur est participant
      final conversations = await _supabase
          .from('conversations')
          .select('id')
          .or('user1_id.eq.$userId,user2_id.eq.$userId');

      int unreadCount = 0;
      if (conversations.isNotEmpty) {
        final conversationIds = (conversations as List).map((c) => c['id']).toList();
        
        final unreadMessages = await _supabase
            .from('messages')
            .select('id')
            .inFilter('conversation_id', conversationIds)
            .eq('is_read', false)
            .neq('sender_id', userId)
            .count();
        
        unreadCount = unreadMessages.count;
      }

      if (mounted) {
        setState(() {
          _pendingOrdersCount = pendingOrders.count;
          _unreadMessagesCount = unreadCount;
        });
      }
    } catch (e) {
      debugPrint('Erreur chargement badges: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _currentIndex,
        selectedItemColor: Theme.of(context).primaryColor,
        unselectedItemColor: Colors.grey,
        onTap: (index) {
          setState(() => _currentIndex = index);
          // Rafraîchir les badges quand on change d'onglet
          _loadBadgeCounts();
        },
        items: [
          const BottomNavigationBarItem(
            icon: Icon(Icons.dashboard),
            label: 'Tableau de bord',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.inventory_2),
            label: 'Produits',
          ),
          BottomNavigationBarItem(
            icon: _buildBadgeIcon(Icons.receipt_long, _pendingOrdersCount),
            label: 'Commandes',
          ),
          BottomNavigationBarItem(
            icon: _buildBadgeIcon(Icons.chat, _unreadMessagesCount),
            label: 'Messages',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.store),
            label: 'Ma Boutique',
          ),
        ],
      ),
    );
  }

  Widget _buildBadgeIcon(IconData icon, int count) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(icon),
        if (count > 0)
          Positioned(
            right: -8,
            top: -4,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                color: AppTheme.accentColor,
                shape: BoxShape.circle,
              ),
              constraints: const BoxConstraints(
                minWidth: 16,
                minHeight: 16,
              ),
              child: Text(
                count > 99 ? '99+' : '$count',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }
}
