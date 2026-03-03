import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:async';
import '../../../../core/theme/app_theme.dart';
import 'delivery_home_screen.dart';
import 'delivery_history_screen.dart';
import 'delivery_earnings_screen.dart';
import 'delivery_profile_screen.dart';
import '../../../shared/presentation/pages/conversations_list_screen.dart';

/// Écran principal du livreur avec navigation fixe par onglets
/// Interface style Bolt Food - épurée et simple
class DeliveryMainScreen extends StatefulWidget {
  final int initialIndex;

  const DeliveryMainScreen({super.key, this.initialIndex = 0});

  @override
  State<DeliveryMainScreen> createState() => _DeliveryMainScreenState();
}

class _DeliveryMainScreenState extends State<DeliveryMainScreen>
    with WidgetsBindingObserver {
  late int _currentIndex;
  final _supabase = Supabase.instance.client;

  // Compteurs pour les badges
  int _pendingDeliveriesCount = 0;
  int _unreadMessagesCount = 0;
  Timer? _badgeRefreshTimer;

  final List<Widget> _screens = [
    const DeliveryHomeScreen(), // Nouvelle interface épurée style Bolt
    const DeliveryHistoryScreen(showBottomNav: false),
    const DeliveryEarningsScreen(showBottomNav: false),
    const ConversationsListScreen(),
    const DeliveryProfileScreen(showBottomNav: false),
  ];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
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
      // Récupérer le delivery_person_id à partir du user_id
      final dpProfile = await _supabase
          .from('delivery_persons')
          .select('id')
          .eq('user_id', userId)
          .maybeSingle();

      final deliveryPersonId = dpProfile?['id'];

      // Compter les livraisons en attente assignées à ce livreur
      int pendingCount = 0;
      if (deliveryPersonId != null) {
        final pendingDeliveries = await _supabase
            .from('delivery_assignments')
            .select('id')
            .eq('delivery_person_id', deliveryPersonId)
            .inFilter('status', ['assigned', 'picked_up'])
            .count();
        pendingCount = pendingDeliveries.count;
      }

      // Compter les messages non lus
      final conversations = await _supabase
          .from('conversations')
          .select('id')
          .or('user1_id.eq.$userId,user2_id.eq.$userId');

      int unreadCount = 0;
      if (conversations.isNotEmpty) {
        final conversationIds = (conversations as List)
            .map((c) => c['id'])
            .toList();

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
          _pendingDeliveriesCount = pendingCount;
          _unreadMessagesCount = unreadCount;
        });
      }
    } catch (e) {
      debugPrint('Erreur chargement badges livreur: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: _screens),
      bottomNavigationBar: Container(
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
          child: BottomNavigationBar(
            type: BottomNavigationBarType.fixed,
            currentIndex: _currentIndex,
            backgroundColor: Colors.white,
            elevation: 0,
            selectedItemColor: Colors.orange,
            unselectedItemColor: Colors.grey,
            onTap: (index) {
              setState(() => _currentIndex = index);
              // Rafraîchir les badges quand on change d'onglet
              _loadBadgeCounts();
            },
            items: [
              BottomNavigationBarItem(
                icon: _buildBadgeIcon(Icons.dashboard, _pendingDeliveriesCount),
                label: 'Accueil',
              ),
              const BottomNavigationBarItem(
                icon: Icon(Icons.history),
                label: 'Historique',
              ),
              const BottomNavigationBarItem(
                icon: Icon(Icons.account_balance_wallet),
                label: 'Gains',
              ),
              BottomNavigationBarItem(
                icon: _buildBadgeIcon(Icons.chat, _unreadMessagesCount),
                label: 'Messages',
              ),
              const BottomNavigationBarItem(
                icon: Icon(Icons.person),
                label: 'Profil',
              ),
            ],
          ),
        ),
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
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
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
