import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../services/user_mode_service.dart';

/// Helper pour gérer la navigation retour de manière cohérente
class NavigationHelper {
  static final UserModeService _userModeService = UserModeService();

  /// Retourne à l'écran précédent de manière intelligente
  /// - Si on peut faire pop(), on le fait
  /// - Sinon, on redirige vers le dashboard approprié selon le mode
  static void goBack(BuildContext context, {String? vendorFallback, String? clientFallback}) {
    if (context.canPop()) {
      context.pop();
    } else {
      // Fallback selon le mode utilisateur
      if (_userModeService.isVendorMode) {
        context.go(vendorFallback ?? '/vendor/dashboard');
      } else {
        context.go(clientFallback ?? '/home');
      }
    }
  }

  /// Retourne au dashboard principal selon le mode
  static void goToDashboard(BuildContext context) {
    if (_userModeService.isVendorMode) {
      context.go('/vendor/dashboard');
    } else {
      context.go('/home');
    }
  }

  /// Retourne au profil selon le mode
  static void goToProfile(BuildContext context) {
    if (_userModeService.isVendorMode) {
      context.go('/vendor/profile');
    } else {
      context.go('/profile');
    }
  }

  /// Vérifie si l'utilisateur est en mode vendeur
  static bool get isVendorMode => _userModeService.isVendorMode;
}
