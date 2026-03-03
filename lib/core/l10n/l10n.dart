import 'package:flutter/material.dart';
import '../services/language_service.dart';
import 'app_translations.dart';

/// Extension pour accéder facilement aux traductions depuis le BuildContext
extension LocalizationExtension on BuildContext {
  /// Accès rapide aux traductions
  /// Usage: context.tr.home, context.tr.cart, etc.
  AppTranslations get tr => LanguageService().tr;
  
  /// Accès au code de langue actuel
  String get languageCode => LanguageService().currentLanguageCode;
}

/// Alias global pour les traductions
/// Usage: tr.home, tr.cart, etc.
AppTranslations get tr => LanguageService.translations;
