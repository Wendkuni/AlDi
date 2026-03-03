import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:async';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/login_required_dialog.dart';
import '../../../../core/l10n/l10n.dart';
import 'home_screen.dart';
import 'live_streams_screen.dart';
import 'orders_screen.dart';
import 'profile_screen.dart';
import '../../../shared/presentation/pages/conversations_list_screen.dart';

/// Écran principal du client avec navigation par onglets
/// Utilise IndexedStack pour garder les écrans en mémoire
class ClientMainScreen extends StatefulWidget {
  final int initialIndex;

  const ClientMainScreen({super.key, this.initialIndex = 0});

  @override
  State<ClientMainScreen> createState() => _ClientMainScreenState();
}

class _ClientMainScreenState extends State<ClientMainScreen>
    with WidgetsBindingObserver {
  late int _currentIndex;
  final _supabase = Supabase.instance.client;

  // Compteurs pour les badges
  int _unreadMessagesCount = 0;
  int _pendingOrdersCount = 0;
  Timer? _badgeRefreshTimer;

  // Écouter les changements d'authentification
  StreamSubscription<AuthState>? _authSubscription;

  // Écrans chargés à la demande pour optimiser la mémoire
  final Map<int, Widget> _loadedScreens = {};

  // Clé pour forcer la recréation des écrans après changement d'auth
  int _screenKey = 0;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    WidgetsBinding.instance.addObserver(this);
    _loadBadgeCounts();
    // Rafraîchir les badges toutes les 10 secondes
    _badgeRefreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _loadBadgeCounts();
    });

    // Écouter les changements d'authentification pour rafraîchir les écrans
    _authSubscription = _supabase.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.signedIn) {
        // Utilisateur connecté: vider le cache des écrans pour forcer le rechargement
        debugPrint('🔐 Utilisateur connecté - rafraîchissement des écrans');
        _clearScreenCache();
        _loadBadgeCounts();
      } else if (data.event == AuthChangeEvent.signedOut) {
        // Utilisateur déconnecté: vider le cache et réinitialiser
        debugPrint('🔐 Utilisateur déconnecté - réinitialisation des écrans');
        _clearScreenCache();
        setState(() {
          _unreadMessagesCount = 0;
          _pendingOrdersCount = 0;
        });
      }
    });
  }

  /// Vider le cache des écrans pour forcer leur rechargement
  void _clearScreenCache() {
    if (mounted) {
      setState(() {
        _loadedScreens.clear();
        _screenKey++; // Incrémenter la clé pour forcer la recréation
      });
    }
  }

  @override
  void dispose() {
    _badgeRefreshTimer?.cancel();
    _authSubscription?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadBadgeCounts();
    }
  }

  Future<void> _loadBadgeCounts() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      // Compter les commandes en cours
      final pendingOrders = await _supabase
          .from('orders')
          .select('id')
          .eq('customer_id', userId)
          .inFilter('status', ['pending', 'confirmed', 'preparing', 'shipped'])
          .count();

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
          _pendingOrdersCount = pendingOrders.count;
          _unreadMessagesCount = unreadCount;
        });
      }
    } catch (e) {
      debugPrint('Erreur chargement badges: $e');
    }
  }

  Widget _getScreen(int index) {
    // Charger l'écran à la demande et le garder en cache
    // Utilise _screenKey pour forcer la recréation après changement d'auth
    if (!_loadedScreens.containsKey(index)) {
      switch (index) {
        case 0:
          _loadedScreens[index] = HomeScreen(key: ValueKey('home_$_screenKey'));
          break;
        case 1:
          _loadedScreens[index] = LiveStreamsScreen(
            key: ValueKey('lives_$_screenKey'),
          );
          break;
        case 2:
          _loadedScreens[index] = OrdersScreen(
            key: ValueKey('orders_$_screenKey'),
          );
          break;
        case 3:
          _loadedScreens[index] = ConversationsListScreen(
            key: ValueKey('conversations_$_screenKey'),
          );
          break;
        case 4:
          _loadedScreens[index] = ProfileScreen(
            key: ValueKey('profile_$_screenKey'),
          );
          break;
        default:
          _loadedScreens[index] = HomeScreen(
            key: ValueKey('home_default_$_screenKey'),
          );
      }
    }
    return _loadedScreens[index]!;
  }

  void _onTabSelected(int index) {
    final isLoggedIn = _supabase.auth.currentUser != null;

    // Vérifier si l'utilisateur doit être connecté pour accéder à cet onglet
    if (!isLoggedIn && (index == 2 || index == 3)) {
      final message = index == 2
          ? 'Connectez-vous pour voir vos commandes'
          : 'Connectez-vous pour accéder à vos messages';
      LoginRequiredDialog.show(context, message: message);
      return;
    }

    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final tr = context.tr;

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: List.generate(5, (index) => _getScreen(index)),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildNavItem(icon: Icons.home, label: tr.home, index: 0),
                _buildNavItem(icon: Icons.live_tv, label: 'Lives', index: 1),
                _buildNavItem(
                  icon: Icons.shopping_bag_outlined,
                  label: tr.orders,
                  index: 2,
                  badgeCount: _pendingOrdersCount,
                ),
                _buildNavItem(
                  icon: Icons.chat_bubble_outline,
                  label: tr.messages,
                  index: 3,
                  badgeCount: _unreadMessagesCount,
                ),
                _buildNavItem(
                  icon: Icons.person_outline,
                  label: tr.profile,
                  index: 4,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required IconData icon,
    required String label,
    required int index,
    int badgeCount = 0,
  }) {
    final isActive = _currentIndex == index;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _onTabSelected(index),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    icon,
                    color: isActive ? AppTheme.primaryColor : Colors.grey[600],
                    size: 24,
                  ),
                  if (badgeCount > 0)
                    Positioned(
                      right: -8,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 16,
                          minHeight: 16,
                        ),
                        child: Text(
                          badgeCount > 99 ? '99+' : '$badgeCount',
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
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: isActive ? AppTheme.primaryColor : Colors.grey[600],
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
