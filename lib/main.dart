import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'core/services/supabase_service.dart';
import 'core/services/audio_service.dart';
import 'core/services/cache_service.dart';
import 'core/services/cart_service.dart';
import 'core/services/connectivity_service.dart';
import 'core/services/sync_service.dart';
import 'core/services/language_service.dart';
import 'core/services/notification_preferences_service.dart';
import 'core/services/push_notification_service.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/router.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Capturer les erreurs Flutter
  FlutterError.onError = (details) {
    debugPrint('FlutterError: ${details.exception}');
    debugPrint('Stack: ${details.stack}');
  };
  
  try {
    // Initialize Cache Service (en premier pour le mode hors ligne)
    await CacheService().init();
    debugPrint('✅ CacheService initialized');
    
    // Initialize Connectivity Service
    try {
      await ConnectivityService().init();
      debugPrint('✅ ConnectivityService initialized');
    } catch (e) {
      debugPrint('⚠️ ConnectivityService failed: $e');
      // Continue anyway - not critical
    }
    
    // Initialize Sync Service (pour les actions hors-ligne)
    try {
      await SyncService().init();
      debugPrint('✅ SyncService initialized');
    } catch (e) {
      debugPrint('⚠️ SyncService failed: $e');
    }
    
    // Initialize Supabase
    await SupabaseService.initialize();
    debugPrint('✅ SupabaseService initialized');
    
    // Initialize Audio Service
    try {
      await AudioService().init();
      debugPrint('✅ AudioService initialized');
    } catch (e) {
      debugPrint('⚠️ AudioService failed: $e');
    }
    
    // Initialize Cart Service (après Supabase)
    try {
      await CartService().init();
      debugPrint('✅ CartService initialized');
    } catch (e) {
      debugPrint('⚠️ CartService failed: $e');
    }
    
    // Initialize Language Service
    try {
      await LanguageService().initialize();
      debugPrint('✅ LanguageService initialized');
    } catch (e) {
      debugPrint('⚠️ LanguageService failed: $e');
    }
    
    // Initialize Notification Preferences
    try {
      await NotificationPreferencesService().loadPreferences();
      debugPrint('✅ NotificationPreferencesService initialized');
    } catch (e) {
      debugPrint('⚠️ NotificationPreferencesService failed: $e');
    }
    
    // Initialize Push Notification Service
    try {
      await PushNotificationService().initialize();
      debugPrint('✅ PushNotificationService initialized');
    } catch (e) {
      debugPrint('⚠️ PushNotificationService failed: $e');
    }
    
    // Nettoyer le cache expiré en arrière-plan
    CacheService().clearExpired();
    
  } catch (e, stack) {
    debugPrint('❌ Critical initialization error: $e');
    debugPrint('Stack: $stack');
  }
  
  // Configure Google Fonts to allow fetching fonts at runtime (for Chinese support)
  GoogleFonts.config.allowRuntimeFetching = true;
  
  // NotificationService will be initialized when user logs in
  
  runApp(const AldiApp());
}

class AldiApp extends StatefulWidget {
  const AldiApp({super.key});

  @override
  State<AldiApp> createState() => _AldiAppState();
}

class _AldiAppState extends State<AldiApp> {
  final _languageService = LanguageService();
  
  @override
  void initState() {
    super.initState();
    // Écouter les changements de langue pour reconstruire l'app
    _languageService.addListener(_onLanguageChanged);
  }
  
  @override
  void dispose() {
    _languageService.removeListener(_onLanguageChanged);
    super.dispose();
  }
  
  void _onLanguageChanged() {
    if (mounted) {
      setState(() {});
    }
  }
  
  /// Get theme with appropriate font for the current locale
  ThemeData _getThemeForLocale(ThemeData baseTheme) {
    final languageCode = _languageService.currentLocale.languageCode;
    
    // Use Noto Sans SC for Chinese locale
    if (languageCode == 'zh') {
      return baseTheme.copyWith(
        textTheme: GoogleFonts.notoSansScTextTheme(baseTheme.textTheme),
      );
    }
    
    return baseTheme;
  }

  @override
  Widget build(BuildContext context) {
    // Get the appropriate theme based on current locale
    final theme = _getThemeForLocale(AppTheme.lightTheme);
    final darkTheme = _getThemeForLocale(AppTheme.darkTheme);
    
    return MaterialApp.router(
      title: 'AlDi',
      debugShowCheckedModeBanner: false,
      theme: theme,
      darkTheme: darkTheme,
      themeMode: ThemeMode.system,
      locale: _languageService.currentLocale,
      supportedLocales: LanguageService.supportedLanguages.map((l) => Locale(l.code)),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: AppRouter.router,
      builder: (context, child) {
        // Wrap in MediaQuery to ensure proper safe area handling
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(
              MediaQuery.of(context).textScaler.scale(1.0).clamp(0.8, 1.2),
            ),
          ),
          child: Stack(
            children: [
              // Main app content
              Positioned.fill(
                child: child ?? const SizedBox(),
              ),
              // Connection banner on top
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _ConnectionBanner(),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Banner qui s'affiche quand la connexion est mauvaise
class _ConnectionBanner extends StatelessWidget {
  const _ConnectionBanner();
  
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ConnectionQuality>(
      stream: ConnectivityService().qualityStream,
      initialData: ConnectivityService().currentQuality,
      builder: (context, snapshot) {
        final quality = snapshot.data ?? ConnectionQuality.good;
        
        if (quality == ConnectionQuality.good) {
          return const SizedBox.shrink();
        }
        
        Color backgroundColor;
        String message;
        IconData icon;
        
        switch (quality) {
          case ConnectionQuality.none:
            backgroundColor = Colors.red.shade700;
            message = 'Hors ligne - Mode limité actif';
            icon = Icons.wifi_off;
          case ConnectionQuality.poor:
            backgroundColor = Colors.orange.shade700;
            message = 'Connexion faible';
            icon = Icons.signal_wifi_bad;
          case ConnectionQuality.moderate:
            backgroundColor = Colors.amber.shade700;
            message = 'Connexion moyenne';
            icon = Icons.wifi_2_bar;
          default:
            return const SizedBox.shrink();
        }
        
        return Material(
          color: backgroundColor,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: Colors.white, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    message,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (quality == ConnectionQuality.none) ...[
                    const SizedBox(width: 8),
                    _PendingSyncBadge(),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Badge showing pending sync count
class _PendingSyncBadge extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SyncStatus>(
      stream: SyncService().syncStatusStream,
      builder: (context, syncSnapshot) {
        final pending = SyncService().pendingCount;
        if (pending > 0) {
          return Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 2,
            ),
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '$pending en attente',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
              ),
            ),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }
}
