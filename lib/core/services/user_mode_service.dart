import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'cart_service.dart';

/// Service pour gérer le mode d'affichage de l'utilisateur
/// Permet aux vendeurs de basculer entre mode Vendeur et mode Acheteur
class UserModeService extends ChangeNotifier {
  static final UserModeService _instance = UserModeService._internal();
  factory UserModeService() => _instance;
  UserModeService._internal();

  static const String _modeKey = 'user_display_mode';
  
  String _actualUserType = 'customer'; // Type réel de l'utilisateur dans la BD
  String _displayMode = 'customer'; // Mode d'affichage actuel
  bool _initialized = false;

  /// Type réel de l'utilisateur (ne change jamais sauf en BD)
  String get actualUserType => _actualUserType;
  
  /// Mode d'affichage actuel (peut être changé par l'utilisateur)
  String get displayMode => _displayMode;
  
  /// L'utilisateur est-il en mode vendeur ?
  bool get isVendorMode => _displayMode == 'vendor' || _displayMode == 'premium_vendor';
  
  /// L'utilisateur est-il réellement un vendeur ?
  bool get isActualVendor => _actualUserType == 'vendor' || _actualUserType == 'premium_vendor';
  
  /// L'utilisateur peut-il basculer de mode ?
  bool get canSwitchMode => isActualVendor;

  /// Initialiser le service avec le type d'utilisateur réel
  Future<void> initialize(String userType) async {
    _actualUserType = userType;
    
    final prefs = await SharedPreferences.getInstance();
    final savedMode = prefs.getString(_modeKey);
    
    // Si l'utilisateur est un vendeur, restaurer son dernier mode choisi
    // Sinon, utiliser son type réel
    if (isActualVendor && savedMode != null) {
      _displayMode = savedMode;
    } else {
      _displayMode = userType;
    }
    
    _initialized = true;
    notifyListeners();
  }

  /// Basculer vers le mode Vendeur
  Future<void> switchToVendorMode() async {
    if (!isActualVendor) return;
    
    _displayMode = _actualUserType; // vendor ou premium_vendor
    await _saveMode();
    notifyListeners();
  }

  /// Basculer vers le mode Acheteur
  Future<void> switchToCustomerMode() async {
    if (!isActualVendor) return;
    
    _displayMode = 'customer';
    await _saveMode();
    
    // Vider le panier quand on bascule en mode acheteur
    // Car le vendeur ne doit pas garder d'articles de test
    debugPrint('🔄 UserModeService: Basculement en mode acheteur - vidage du panier...');
    
    // Vider le panier local ET en ligne
    final cartService = CartService();
    await cartService.clearLocalCart(); // Vider le panier local
    final success = await cartService.clearCart(); // Vider le panier en ligne
    
    debugPrint('🛍️ Panier vidé lors du basculement en mode acheteur - success: $success');
    
    notifyListeners();
  }

  /// Basculer entre les modes
  Future<void> toggleMode() async {
    if (!isActualVendor) return;
    
    if (isVendorMode) {
      await switchToCustomerMode();
    } else {
      await switchToVendorMode();
    }
  }

  Future<void> _saveMode() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_modeKey, _displayMode);
  }

  /// Réinitialiser (utilisé lors de la déconnexion)
  Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_modeKey);
    _actualUserType = 'customer';
    _displayMode = 'customer';
    _initialized = false;
    notifyListeners();
  }
  
  /// Route initiale basée sur le mode d'affichage
  String get initialRoute {
    if (_displayMode == 'admin') {
      return '/admin/dashboard';
    } else if (_displayMode == 'delivery') {
      return '/delivery/dashboard';
    } else if (isVendorMode) {
      return '/vendor/dashboard';
    } else {
      return '/home';
    }
  }
}
