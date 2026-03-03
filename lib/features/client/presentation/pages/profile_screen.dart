import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/services/user_mode_service.dart';
import '../../../../core/services/cart_service.dart';
import '../../../../core/services/language_service.dart';
import '../../../../core/services/push_notification_service.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../gamification/data/gamification_service.dart';
import '../../../gamification/domain/user_points_model.dart';
import 'edit_profile_screen.dart';
import 'help_center_screen.dart';
import 'notification_settings_screen.dart';
import 'language_settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _supabase = Supabase.instance.client;
  
  bool _isLoading = true;
  Map<String, dynamic>? _userData;
  bool _isGuest = false;
  UserPointsModel? _userPoints;
  
  // Écouter les changements d'authentification
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _loadUserData();
    
    // Écouter les changements d'authentification pour recharger le profil
    _authSubscription = _supabase.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.signedIn) {
        debugPrint('🔐 ProfileScreen: Utilisateur connecté - rechargement du profil');
        _loadUserData();
      } else if (data.event == AuthChangeEvent.signedOut) {
        debugPrint('🔐 ProfileScreen: Utilisateur déconnecté');
        if (mounted) {
          setState(() {
            _isGuest = true;
            _userData = null;
          });
        }
      }
    });
  }
  
  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    setState(() => _isLoading = true);
    
    try {
      final user = _supabase.auth.currentUser;
      
      // Si pas de user, c'est un invité
      if (user == null) {
        setState(() {
          _isGuest = true;
          _isLoading = false;
        });
        return;
      }

      // Charger les points en parallèle
      final pointsFuture = GamificationService.getUserPoints();

      // Utiliser maybeSingle au lieu de single pour éviter l'erreur si aucun résultat
      final response = await _supabase
          .from('users')
          .select()
          .eq('id', user.id)
          .maybeSingle();

      // Attendre les points
      final points = await pointsFuture;

      if (response == null) {
        // L'utilisateur n'existe pas dans la table users, créer un profil par défaut
        final metadata = user.userMetadata ?? {};
        final newUser = {
          'id': user.id,
          'email': user.email,
          'phone': metadata['phone'] ?? user.email ?? 'Non défini',
          'full_name': metadata['full_name'] ?? 'Utilisateur',
          'user_type': metadata['user_type'] ?? 'customer',
          'created_at': DateTime.now().toIso8601String(),
        };
        
        await _supabase.from('users').upsert(newUser);
        
        setState(() {
          _userData = newUser;
          _userPoints = points;
          _isLoading = false;
        });
      } else {
        setState(() {
          _userData = response;
          _userPoints = points;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
      setState(() => _isLoading = false);
    }
  }

  Future<void> _logout() async {
    try {
      // Arrêter les vérifications actives mais garder les notifications
      PushNotificationService().stopActiveChecks();
      // Réinitialiser le service de mode utilisateur
      await UserModeService().reset();
      // Réinitialiser le panier (vider le panier local)
      await CartService().clearCart();
      await _supabase.auth.signOut();
      if (mounted) {
        setState(() {
          _isGuest = true;
          _userData = null;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur de déconnexion: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isGuest ? tr.profile : tr.profile),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _isGuest
              ? _buildGuestView()
              : _userData == null
                  ? Center(child: Text(tr.noResults))
                  : _buildUserView(),
      // Note: bottomNavigationBar géré par ClientMainScreen
    );
  }

  // Vue pour les utilisateurs non connectés (invités)
  Widget _buildGuestView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SizedBox(height: 40),
          
          // Icône invité
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.primaryColor.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.person_outline,
              size: 80,
              color: AppTheme.primaryColor,
            ),
          ),
          
          const SizedBox(height: 24),
          
          Text(
            'Invité',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          
          const SizedBox(height: 8),
          
          Text(
            'Connectez-vous pour accéder à toutes les fonctionnalités',
            style: TextStyle(
              color: Colors.grey[600],
              fontSize: 16,
            ),
            textAlign: TextAlign.center,
          ),
          
          const SizedBox(height: 40),
          
          // Bouton Se connecter
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => context.push('/login'),
              icon: const Icon(Icons.login),
              label: const Text('Se connecter'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
          
          const SizedBox(height: 16),
          
          // Bouton Créer un compte
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => context.push('/register'),
              icon: const Icon(Icons.person_add),
              label: const Text('Créer un compte'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
          
          const SizedBox(height: 40),
          
          // Avantages de créer un compte
          _buildAdvantagesSection(),
          
          const SizedBox(height: 24),
          
          // Support
          _buildSection(
            'Support',
            [
              _buildActionTile(
                Icons.help,
                'Centre d\'aide',
                () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const HelpCenterScreen(),
                    ),
                  );
                },
              ),
              _buildActionTile(
                Icons.info,
                'À propos',
                () {
                  showAboutDialog(
                    context: context,
                    applicationName: 'AlDi',
                    applicationVersion: '1.0.0',
                    applicationLegalese: '© 2026 ALDI\nPlateforme de marketplace du Burkina Faso',
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAdvantagesSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.primaryColor.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppTheme.primaryColor.withOpacity(0.2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.star,
                color: AppTheme.primaryColor,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text(
                'Pourquoi créer un compte ?',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildAdvantageItem(Icons.shopping_cart, 'Sauvegarder votre panier'),
          _buildAdvantageItem(Icons.history, 'Suivre vos commandes'),
          _buildAdvantageItem(Icons.favorite, 'Gérer vos favoris'),
          _buildAdvantageItem(Icons.chat_bubble, 'Discuter avec les vendeurs'),
          _buildAdvantageItem(Icons.store, 'Devenir vendeur sur AlDi'),
        ],
      ),
    );
  }

  Widget _buildAdvantageItem(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Colors.grey[600]),
          const SizedBox(width: 12),
          Text(
            text,
            style: TextStyle(color: Colors.grey[700]),
          ),
        ],
      ),
    );
  }

  // Vue pour les utilisateurs connectés
  Widget _buildUserView() {
    return RefreshIndicator(
      onRefresh: _loadUserData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          children: [
            // En-tête du profil
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: AppTheme.primaryGradient,
              ),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 50,
                    backgroundColor: Colors.white,
                    child: Text(
                      (_userData!['full_name'] ?? 'U')[0].toUpperCase(),
                      style: const TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _userData!['full_name'] ?? 'Utilisateur',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _userData!['phone'] ?? '',
                    style: const TextStyle(
                      fontSize: 16,
                      color: Colors.white70,
                    ),
                  ),
                  // Affichage des points
                  const SizedBox(height: 16),
                  GestureDetector(
                    onTap: () => context.push('/points-shop'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.stars, color: Colors.amber, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            '${_userPoints?.availablePoints ?? 0} points',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right, color: Colors.white70, size: 18),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Informations personnelles
            _buildSection(
              'Informations personnelles',
              [
                _buildInfoTile(
                  Icons.person,
                  'Nom complet',
                  _userData!['full_name'] ?? 'Non défini',
                ),
                _buildInfoTile(
                  Icons.phone,
                  'Téléphone',
                  _userData!['phone'] ?? 'Non défini',
                ),
                _buildInfoTile(
                  Icons.location_city,
                  'Ville',
                  _userData!['city'] ?? 'Non défini',
                ),
                if (_userData!['cnib_number'] != null && _userData!['cnib_number'].toString().isNotEmpty)
                  _buildInfoTile(
                    Icons.badge,
                    'Numéro CNIB',
                    _userData!['cnib_number'],
                  ),
                _buildInfoTile(
                  Icons.account_circle,
                  'Type de compte',
                  _getUserTypeLabel(_userData!['user_type']),
                ),
              ],
            ),

            // Actions
            _buildSection(
              'Actions',
              [
                _buildActionTile(
                  Icons.edit,
                  'Modifier le profil',
                  () async {
                    final result = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (context) => EditProfileScreen(userData: _userData!),
                      ),
                    );
                    // Recharger les données si le profil a été mis à jour
                    if (result == true) {
                      _loadUserData();
                    }
                  },
                ),
              ],
            ),

            // Récompenses et Fidélité
            _buildSection(
              'Récompenses',
              [
                _buildActionTile(
                  Icons.stars,
                  'Boutique de Points',
                  () => context.push('/points-shop'),
                ),
                _buildActionTile(
                  Icons.casino,
                  'Roue de la Fortune',
                  () => context.push('/spin-wheel'),
                ),
                _buildActionTile(
                  Icons.calendar_today,
                  'Check-in Quotidien',
                  () => context.push('/checkin'),
                ),
                _buildActionTile(
                  Icons.person_add,
                  'Parrainage',
                  () => context.push('/referral'),
                ),
              ],
            ),

            // Section Vendeur - Afficher si l'utilisateur est vendeur
            if (_userData!['user_type'] == 'vendor' || _userData!['user_type'] == 'premium_vendor')
              _buildSection(
                'Mode Vendeur',
                [
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.store,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                    title: const Text(
                      'Passer en mode Vendeur',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    subtitle: const Text(
                      'Accéder à votre tableau de bord vendeur',
                      style: TextStyle(fontSize: 12),
                    ),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'Basculer',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    onTap: () async {
                      final userModeService = UserModeService();
                      await userModeService.switchToVendorMode();
                      if (mounted) {
                        context.go('/vendor/dashboard');
                      }
                    },
                  ),
                ],
              ),

            // Actions vendeur - Créer boutique si pas encore vendeur
            if (_userData!['user_type'] == 'customer')
              _buildSection(
                'Devenir Vendeur',
                [
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.secondaryColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.storefront,
                        color: AppTheme.secondaryColor,
                      ),
                    ),
                    title: const Text('Créer ma boutique'),
                    subtitle: const Text(
                      'Commencez à vendre sur AlDi',
                      style: TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/vendor/shops'),
                  ),
                ],
              ),

            // Paramètres
            _buildSection(
              'Paramètres',
              [
                _buildActionTile(
                  Icons.notifications,
                  'Notifications',
                  () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const NotificationSettingsScreen(),
                      ),
                    );
                  },
                ),
                _buildActionTileWithValue(
                  Icons.language,
                  'Langue',
                  LanguageService().currentLanguageOption.name,
                  () async {
                    final result = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const LanguageSettingsScreen(),
                      ),
                    );
                    if (result == true && mounted) {
                      setState(() {}); // Rafraîchir pour afficher la nouvelle langue
                    }
                  },
                ),
              ],
            ),

            // Support
            _buildSection(
              'Support',
              [
                _buildActionTile(
                  Icons.help,
                  'Centre d\'aide',
                  () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const HelpCenterScreen(),
                      ),
                    );
                  },
                ),
                _buildActionTile(
                  Icons.info,
                  'À propos',
                  () {
                    showAboutDialog(
                      context: context,
                      applicationName: 'AlDi',
                      applicationVersion: '1.0.0',
                      applicationLegalese: '© 2026 ALDI\nPlateforme de marketplace du Burkina Faso',
                    );
                  },
                ),
              ],
            ),

            // Déconnexion
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Déconnexion'),
                        content: const Text(
                          'Voulez-vous vraiment vous déconnecter ?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Annuler'),
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.pop(context);
                              _logout();
                            },
                            child: const Text(
                              'Déconnexion',
                              style: TextStyle(color: Colors.red),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                  icon: const Icon(Icons.logout, color: Colors.red),
                  label: const Text(
                    'Déconnexion',
                    style: TextStyle(color: Colors.red),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    side: const BorderSide(color: Colors.red),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
        ),
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(children: children),
        ),
      ],
    );
  }

  Widget _buildInfoTile(IconData icon, String title, String value) {
    return ListTile(
      leading: Icon(icon, color: Theme.of(context).primaryColor),
      title: Text(title, style: const TextStyle(fontSize: 14, color: Colors.grey)),
      subtitle: Text(
        value,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
      ),
    );
  }

  Widget _buildActionTile(IconData icon, String title, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }

  Widget _buildActionTileWithValue(IconData icon, String title, String value, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              color: Colors.grey[600],
              fontSize: 14,
            ),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right),
        ],
      ),
      onTap: onTap,
    );
  }

  String _getUserTypeLabel(String? type) {
    switch (type) {
      case 'customer':
        return 'Client';
      case 'vendor':
        return 'Vendeur';
      case 'admin':
        return 'Administrateur';
      default:
        return 'Utilisateur';
    }
  }
}
