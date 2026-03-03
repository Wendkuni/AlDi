import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../l10n/app_translations.dart';

/// Service de gestion des langues de l'application
/// Synchronise la langue avec le compte utilisateur si connecté
class LanguageService extends ChangeNotifier {
  static final LanguageService _instance = LanguageService._internal();
  factory LanguageService() => _instance;
  LanguageService._internal();

  static const String _languageKey = 'app_language';
  
  Locale _currentLocale = const Locale('fr'); // Français par défaut
  
  Locale get currentLocale => _currentLocale;
  String get currentLanguageCode => _currentLocale.languageCode;
  
  /// Obtenir les traductions pour la langue actuelle
  AppTranslations get tr => AppTranslations(_currentLocale.languageCode);
  
  /// Méthode statique pour accès rapide aux traductions
  static AppTranslations get translations => LanguageService().tr;
  
  /// Liste des langues supportées
  static const List<LanguageOption> supportedLanguages = [
    LanguageOption(
      code: 'fr',
      name: 'Français',
      nativeName: 'Français',
      flag: '🇫🇷',
    ),
    LanguageOption(
      code: 'en',
      name: 'English',
      nativeName: 'English',
      flag: '🇬🇧',
    ),
    LanguageOption(
      code: 'zh',
      name: 'Chinese',
      nativeName: '中文',
      flag: '🇨🇳',
    ),
  ];
  
  /// Initialiser le service et charger la langue sauvegardée
  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedLanguage = prefs.getString(_languageKey);
      
      // Essayer de charger la langue depuis le compte utilisateur si connecté
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        final userLanguage = await _loadUserLanguageFromDB(user.id);
        if (userLanguage != null) {
          _currentLocale = Locale(userLanguage);
          // Synchroniser aussi dans SharedPreferences
          await prefs.setString(_languageKey, userLanguage);
          debugPrint('🌐 Language loaded from user account: $userLanguage');
          return;
        }
      }
      
      // Sinon utiliser la langue locale
      if (savedLanguage != null) {
        _currentLocale = Locale(savedLanguage);
      }
      
      debugPrint('🌐 Language initialized: ${_currentLocale.languageCode}');
    } catch (e) {
      debugPrint('Error initializing language service: $e');
    }
  }
  
  /// Charger la langue depuis le compte utilisateur (quand il se connecte)
  Future<void> loadUserLanguage(String userId) async {
    try {
      final userLanguage = await _loadUserLanguageFromDB(userId);
      if (userLanguage != null && userLanguage != _currentLocale.languageCode) {
        _currentLocale = Locale(userLanguage);
        
        // Synchroniser avec SharedPreferences
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_languageKey, userLanguage);
        
        notifyListeners();
        debugPrint('🌐 User language loaded: $userLanguage');
      }
    } catch (e) {
      debugPrint('Error loading user language: $e');
    }
  }
  
  /// Charger la langue depuis la base de données
  Future<String?> _loadUserLanguageFromDB(String userId) async {
    try {
      final response = await Supabase.instance.client
          .from('users')
          .select('language')
          .eq('id', userId)
          .maybeSingle();
      
      return response?['language'] as String?;
    } catch (e) {
      debugPrint('Error loading language from DB: $e');
      return null;
    }
  }
  
  /// Changer la langue de l'application
  Future<void> setLanguage(String languageCode) async {
    if (_currentLocale.languageCode == languageCode) return;
    
    try {
      // Sauvegarder localement
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_languageKey, languageCode);
      
      // Sauvegarder dans le compte utilisateur si connecté
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        await _saveUserLanguageToDB(user.id, languageCode);
      }
      
      _currentLocale = Locale(languageCode);
      notifyListeners();
      
      debugPrint('🌐 Language changed to: $languageCode');
    } catch (e) {
      debugPrint('Error setting language: $e');
    }
  }
  
  /// Sauvegarder la langue dans la base de données
  Future<void> _saveUserLanguageToDB(String userId, String languageCode) async {
    try {
      await Supabase.instance.client
          .from('users')
          .update({'language': languageCode})
          .eq('id', userId);
      
      debugPrint('🌐 Language saved to user account: $languageCode');
    } catch (e) {
      debugPrint('Error saving language to DB: $e');
    }
  }
  
  /// Obtenir l'option de langue actuelle
  LanguageOption get currentLanguageOption {
    return supportedLanguages.firstWhere(
      (lang) => lang.code == _currentLocale.languageCode,
      orElse: () => supportedLanguages.first,
    );
  }
  
  /// Obtenir le nom de la langue
  String getLanguageName(String code) {
    final option = supportedLanguages.firstWhere(
      (lang) => lang.code == code,
      orElse: () => supportedLanguages.first,
    );
    return option.name;
  }
}

/// Modèle pour une option de langue
class LanguageOption {
  final String code;
  final String name;
  final String nativeName;
  final String flag;
  
  const LanguageOption({
    required this.code,
    required this.name,
    required this.nativeName,
    required this.flag,
  });
}
