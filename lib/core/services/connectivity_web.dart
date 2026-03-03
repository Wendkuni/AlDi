import 'package:flutter/foundation.dart';

/// Mesurer la latence sur web
/// Sur le web, on ne peut pas faire de requêtes cross-origin vers google.com
/// à cause des restrictions CORS. On assume donc une bonne connexion.
Future<int> measureLatency() async {
  // Sur le web, le navigateur gère déjà la connectivité
  // Si l'application Flutter se charge, c'est qu'on a une connexion
  // On retourne une valeur par défaut indiquant une bonne connexion
  debugPrint('📶 Web: Connexion supposée bonne (CORS empêche le ping)');
  return 100; // Bonne connexion par défaut
}
