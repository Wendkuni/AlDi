import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Utilitaire pour gérer et afficher des messages d'erreur compréhensibles
class ErrorHandler {
  /// Convertit une exception technique en message compréhensible pour l'utilisateur
  static String getUserFriendlyMessage(dynamic error) {
    final errorStr = error.toString().toLowerCase();
    
    // ============================================
    // ERREURS DE CONNEXION INTERNET
    // ============================================
    if (error is SocketException || 
        errorStr.contains('socketexception') ||
        errorStr.contains('failed host lookup') ||
        errorStr.contains('connection refused') ||
        errorStr.contains('network is unreachable') ||
        errorStr.contains('no address associated') ||
        errorStr.contains('connection reset') ||
        errorStr.contains('connection closed')) {
      return 'Pas de connexion Internet.\n\nVérifiez que :\n• Votre WiFi ou données mobiles est activé\n• Vous avez accès à Internet\n\nPuis réessayez.';
    }
    
    if (error is TimeoutException ||
        errorStr.contains('timeout') ||
        errorStr.contains('timed out')) {
      return 'La connexion est trop lente.\n\nVérifiez votre connexion Internet et réessayez.';
    }
    
    if (errorStr.contains('no internet') ||
        errorStr.contains('pas de connexion') ||
        errorStr.contains('hors ligne') ||
        errorStr.contains('offline')) {
      return 'Vous êtes hors ligne.\n\nConnectez-vous à Internet pour continuer.';
    }
    
    // ============================================
    // ERREURS D'AUTHENTIFICATION
    // ============================================
    if (errorStr.contains('invalid login credentials') ||
        errorStr.contains('invalid credentials') ||
        errorStr.contains('wrong password') ||
        errorStr.contains('user not found')) {
      return 'Identifiants incorrects.\n\nVérifiez votre email/téléphone et mot de passe.';
    }
    
    if (errorStr.contains('email not confirmed') ||
        errorStr.contains('email not verified')) {
      return 'Email non confirmé.\n\nVérifiez votre boîte mail et cliquez sur le lien de confirmation.';
    }
    
    if (errorStr.contains('user already registered') ||
        errorStr.contains('already exists') ||
        errorStr.contains('déjà utilisé')) {
      return 'Ce compte existe déjà.\n\nEssayez de vous connecter ou utilisez un autre email/téléphone.';
    }
    
    if (errorStr.contains('password') && 
        (errorStr.contains('weak') || errorStr.contains('short'))) {
      return 'Mot de passe trop faible.\n\nUtilisez au moins 6 caractères avec des lettres et chiffres.';
    }
    
    if (errorStr.contains('not authenticated') ||
        errorStr.contains('not logged in') ||
        errorStr.contains('session expired') ||
        errorStr.contains('jwt expired') ||
        errorStr.contains('token expired')) {
      return 'Session expirée.\n\nReconnectez-vous pour continuer.';
    }
    
    if (errorStr.contains('rate limit') ||
        errorStr.contains('too many requests') ||
        errorStr.contains('trop de tentatives')) {
      return 'Trop de tentatives.\n\nPatientez quelques minutes avant de réessayer.';
    }
    
    // ============================================
    // ERREURS DE PERMISSION / AUTORISATION
    // ============================================
    if (errorStr.contains('permission denied') ||
        errorStr.contains('not authorized') ||
        errorStr.contains('access denied') ||
        errorStr.contains('forbidden') ||
        errorStr.contains('403')) {
      return 'Accès refusé.\n\nVous n\'avez pas les droits pour cette action.';
    }
    
    if (errorStr.contains('location') && 
        (errorStr.contains('permission') || errorStr.contains('denied'))) {
      return 'Accès à la localisation refusé.\n\nActivez la localisation dans les paramètres de votre téléphone.';
    }
    
    if (errorStr.contains('camera') && 
        (errorStr.contains('permission') || errorStr.contains('denied'))) {
      return 'Accès à la caméra refusé.\n\nAutorisez l\'accès à la caméra dans les paramètres.';
    }
    
    // ============================================
    // ERREURS DE STOCKAGE / UPLOAD
    // ============================================
    if (errorStr.contains('storage') || errorStr.contains('upload')) {
      if (errorStr.contains('too large') || errorStr.contains('size')) {
        return 'Fichier trop volumineux.\n\nChoisissez une image plus petite (max 5 Mo).';
      }
      if (errorStr.contains('not found') || errorStr.contains('404')) {
        return 'Erreur de stockage.\n\nVeuillez réessayer plus tard.';
      }
      return 'Erreur lors de l\'envoi du fichier.\n\nVérifiez votre connexion et réessayez.';
    }
    
    // ============================================
    // ERREURS DE BASE DE DONNÉES
    // ============================================
    if (errorStr.contains('duplicate') ||
        errorStr.contains('unique constraint') ||
        errorStr.contains('already exists')) {
      return 'Cet élément existe déjà.\n\nVérifiez les informations saisies.';
    }
    
    if (errorStr.contains('foreign key') ||
        errorStr.contains('reference')) {
      return 'Opération impossible.\n\nCet élément est lié à d\'autres données.';
    }
    
    if (errorStr.contains('not found') ||
        errorStr.contains('no rows') ||
        errorStr.contains('404')) {
      return 'Élément introuvable.\n\nIl a peut-être été supprimé ou n\'existe plus.';
    }
    
    // ============================================
    // ERREURS SERVEUR
    // ============================================
    if (errorStr.contains('500') ||
        errorStr.contains('internal server') ||
        errorStr.contains('server error')) {
      return 'Erreur du serveur.\n\nNos équipes travaillent dessus. Réessayez plus tard.';
    }
    
    if (errorStr.contains('503') ||
        errorStr.contains('service unavailable') ||
        errorStr.contains('maintenance')) {
      return 'Service temporairement indisponible.\n\nRéessayez dans quelques minutes.';
    }
    
    // ============================================
    // ERREURS DE PAIEMENT
    // ============================================
    if (errorStr.contains('payment') ||
        errorStr.contains('paiement')) {
      if (errorStr.contains('insufficient') || errorStr.contains('insuffisant')) {
        return 'Solde insuffisant.\n\nRechargez votre compte et réessayez.';
      }
      if (errorStr.contains('declined') || errorStr.contains('refusé')) {
        return 'Paiement refusé.\n\nVérifiez vos informations de paiement.';
      }
      return 'Erreur de paiement.\n\nVérifiez vos informations et réessayez.';
    }
    
    // ============================================
    // ERREURS DE LOCALISATION GPS
    // ============================================
    if (errorStr.contains('location service') ||
        errorStr.contains('gps') ||
        errorStr.contains('geolocation')) {
      return 'Localisation indisponible.\n\nActivez le GPS sur votre téléphone et réessayez.';
    }
    
    // ============================================
    // ERREURS AGORA / LIVE STREAMING
    // ============================================
    if (errorStr.contains('agora') ||
        errorStr.contains('rtc') ||
        errorStr.contains('channel')) {
      return 'Erreur de diffusion vidéo.\n\nVérifiez votre connexion et réessayez.';
    }
    
    // ============================================
    // MESSAGE PAR DÉFAUT
    // ============================================
    // Si l'erreur contient déjà un message lisible, l'utiliser
    if (error is Exception) {
      final msg = error.toString().replaceAll('Exception: ', '');
      if (msg.length < 100 && !msg.contains('Error') && !msg.contains('exception')) {
        return msg;
      }
    }
    
    return 'Une erreur s\'est produite.\n\nVérifiez votre connexion Internet et réessayez.';
  }
  
  /// Affiche un SnackBar avec un message d'erreur user-friendly
  static void showError(BuildContext context, dynamic error, {
    Duration duration = const Duration(seconds: 5),
    SnackBarAction? action,
  }) {
    final message = getUserFriendlyMessage(error);
    
    if (!context.mounted) return;
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.errorColor,
        duration: duration,
        behavior: SnackBarBehavior.floating,
        action: action ?? SnackBarAction(
          label: 'OK',
          textColor: Colors.white,
          onPressed: () {
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
          },
        ),
      ),
    );
  }
  
  /// Affiche un dialogue d'erreur pour les erreurs critiques
  static Future<void> showErrorDialog(BuildContext context, dynamic error, {
    String title = 'Erreur',
    VoidCallback? onRetry,
  }) async {
    final message = getUserFriendlyMessage(error);
    
    if (!context.mounted) return;
    
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.error_outline, color: AppTheme.errorColor),
            const SizedBox(width: 8),
            Text(title),
          ],
        ),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
          if (onRetry != null)
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                onRetry();
              },
              child: const Text('Réessayer'),
            ),
        ],
      ),
    );
  }
  
  /// Détermine si l'erreur est liée à la connexion Internet
  static bool isNetworkError(dynamic error) {
    final errorStr = error.toString().toLowerCase();
    return error is SocketException ||
           error is TimeoutException ||
           errorStr.contains('socketexception') ||
           errorStr.contains('failed host lookup') ||
           errorStr.contains('connection refused') ||
           errorStr.contains('network is unreachable') ||
           errorStr.contains('no internet') ||
           errorStr.contains('timeout') ||
           errorStr.contains('hors ligne');
  }
  
  /// Détermine si l'erreur nécessite une reconnexion
  static bool requiresReauth(dynamic error) {
    final errorStr = error.toString().toLowerCase();
    return errorStr.contains('not authenticated') ||
           errorStr.contains('jwt expired') ||
           errorStr.contains('token expired') ||
           errorStr.contains('session expired');
  }
}

/// Extension pour faciliter l'utilisation
extension ErrorHandlerExtension on BuildContext {
  /// Affiche un message d'erreur user-friendly
  void showErrorMessage(dynamic error) {
    ErrorHandler.showError(this, error);
  }
  
  /// Affiche un dialogue d'erreur
  Future<void> showErrorMessageDialog(dynamic error, {VoidCallback? onRetry}) {
    return ErrorHandler.showErrorDialog(this, error, onRetry: onRetry);
  }
}
