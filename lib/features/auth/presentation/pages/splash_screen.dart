import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yiika_app/core/services/supabase_service.dart';
import 'package:yiika_app/core/services/user_mode_service.dart';
import 'package:yiika_app/core/services/cart_service.dart';
import '../../../../core/theme/app_theme.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    
    _controller = AnimationController(
      duration: const Duration(milliseconds: 2000),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.5, curve: Curves.easeIn),
      ),
    );

    _scaleAnimation = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
      ),
    );

    _controller.forward();

    // Check auth and navigate after animation
    _checkAuthAndNavigate();
  }

  Future<void> _checkAuthAndNavigate() async {
    await Future.delayed(const Duration(seconds: 3)); // Réduit à 3 secondes
    
    if (!mounted) return;
    
    try {
      // Vérifier si c'est la première fois (onboarding)
      final prefs = await SharedPreferences.getInstance();
      final hasSeenOnboarding = prefs.getBool('has_seen_onboarding') ?? false;
      
      if (!hasSeenOnboarding) {
        // Première utilisation → Onboarding
        debugPrint('🔄 Splash: Première fois → Onboarding');
        context.go('/onboarding');
        return;
      }
      
      // Vérifier si l'utilisateur est connecté
      final session = SupabaseService.client.auth.currentSession;
      debugPrint('🔄 Splash: hasSeenOnboarding=true, session=${session != null}');
      
      if (session != null) {
        try {
          // Utilisateur connecté - charger son profil
          final userData = await SupabaseService.client
              .from('users')
              .select('user_type')
              .eq('id', session.user.id)
              .maybeSingle();
          
          if (!mounted) return;
          
          final userType = userData?['user_type'] ?? 'customer';
          
          // Initialiser le service de mode utilisateur
          final userModeService = UserModeService();
          await userModeService.initialize(userType);
          
          // Charger le panier
          await CartService().loadCart();
          
          // Utiliser la route appropriée selon le mode
          final route = userModeService.initialRoute;
          debugPrint('🔄 Splash: connecté, userType=$userType, route=$route');
          
          context.go(route);
        } catch (authError) {
          // Session invalide ou expirée → mode invité
          debugPrint('🔄 Splash: Session invalide, mode invité → /home. Erreur: $authError');
          // Déconnecter proprement pour nettoyer la session invalide
          try {
            await SupabaseService.client.auth.signOut();
          } catch (_) {}
          context.go('/home');
        }
      } else {
        // Non connecté → Aller directement au Home (mode invité)
        debugPrint('🔄 Splash: non connecté, mode invité → /home');
        context.go('/home');
      }
    } catch (e) {
      debugPrint('Splash navigation error: $e');
      // En cas d'erreur, aller au Home en mode invité
      context.go('/home');
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppTheme.primaryColor,
              AppTheme.primaryDark,
            ],
          ),
        ),
        child: Center(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              return FadeTransition(
                opacity: _fadeAnimation,
                child: ScaleTransition(
                  scale: _scaleAnimation,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Logo AlDi
                      Container(
                        width: 200,
                        height: 200,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.3),
                              blurRadius: 30,
                              offset: const Offset(0, 15),
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Image.asset(
                              'assets/images/logo_aldi.png',
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) {
                                // Fallback si l'image n'existe pas encore
                                return Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.store,
                                      size: 80,
                                      color: AppTheme.primaryColor,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'AlDi',
                                      style: TextStyle(
                                        color: AppTheme.primaryColor,
                                        fontSize: 28,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 40),
                      // App name avec arc doré
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Al',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 56,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 2,
                              shadows: [
                                Shadow(
                                  color: Colors.black.withOpacity(0.3),
                                  blurRadius: 10,
                                  offset: const Offset(2, 2),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            'Di',
                            style: TextStyle(
                              color: AppTheme.secondaryColor,
                              fontSize: 56,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 2,
                              shadows: [
                                Shadow(
                                  color: Colors.black.withOpacity(0.3),
                                  blurRadius: 10,
                                  offset: const Offset(2, 2),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          '🇧🇫 Marketplace du Burkina Faso',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(height: 60),
                      // Loading indicator
                      SizedBox(
                        width: 50,
                        height: 50,
                        child: CircularProgressIndicator(
                          valueColor: AlwaysStoppedAnimation<Color>(AppTheme.secondaryColor),
                          strokeWidth: 4,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
