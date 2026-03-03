import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Dialog réutilisable pour demander la connexion
/// Design amélioré avec boutons bien organisés
class LoginRequiredDialog {
  /// Affiche le dialog et retourne true si connecté après
  static Future<bool> show(
    BuildContext context, {
    String title = 'Connexion requise',
    String message = 'Vous devez vous connecter pour continuer.',
    String? feature, // Ex: "envoyer un message", "ajouter aux favoris"
  }) async {
    final customMessage = feature != null
        ? 'Vous devez vous connecter pour $feature.'
        : message;

    final result = await showDialog<String>(
      context: context,
      barrierDismissible: true, // Peut fermer en cliquant dehors
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        contentPadding: const EdgeInsets.all(24),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Icône
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).primaryColor.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.lock_outline,
                size: 40,
                color: Theme.of(context).primaryColor,
              ),
            ),
            const SizedBox(height: 20),
            
            // Titre
            Text(
              title,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            
            // Message
            Text(
              customMessage,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[600],
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            
            Text(
              'Créez un compte gratuitement en quelques secondes.',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[500],
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            
            // Boutons
            Column(
              children: [
                // Bouton principal - Se connecter
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(dialogContext, 'login'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Se connecter',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                
                // Bouton secondaire - Créer un compte
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(dialogContext, 'register'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: BorderSide(color: Theme.of(context).primaryColor),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'Créer un compte',
                      style: TextStyle(
                        fontSize: 16,
                        color: Theme.of(context).primaryColor,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                
                // Bouton Annuler
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, 'cancel'),
                  child: Text(
                    'Annuler',
                    style: TextStyle(
                      color: Colors.grey[600],
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (result == null || result == 'cancel') {
      return false;
    }

    if (result == 'login') {
      if (context.mounted) {
        await context.push('/login');
      }
    } else if (result == 'register') {
      if (context.mounted) {
        await context.push('/register');
      }
    }

    // Vérifier si l'utilisateur est maintenant connecté
    return Supabase.instance.client.auth.currentUser != null;
  }

  /// Vérifie si connecté, sinon affiche le dialog
  /// Retourne true si connecté (ou vient de se connecter)
  static Future<bool> requireLogin(
    BuildContext context, {
    String? feature,
  }) async {
    // Déjà connecté ?
    if (Supabase.instance.client.auth.currentUser != null) {
      return true;
    }

    // Afficher le dialog
    return show(context, feature: feature);
  }
}
