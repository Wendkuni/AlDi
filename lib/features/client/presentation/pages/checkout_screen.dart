import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:math' show sin, cos, sqrt, asin, pi;
import '../../../../core/services/location_service.dart';
import '../../../../core/services/cart_service.dart';
import '../../../../core/widgets/auto_location_widget.dart';
import '../../../../core/widgets/ad_banner_widget.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/error_handler.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _supabase = Supabase.instance.client;
  final _formKey = GlobalKey<FormState>();

  bool _isLoading = true;
  bool _isProcessing = false;
  List<Map<String, dynamic>> _cartItems = [];

  // Mode de livraison: 'pickup', 'vendor_delivery', 'aldi_delivery'
  String _deliveryMode = 'vendor_delivery';

  // Données de localisation
  LocationData? _deliveryLocation;
  String? _shopAddress;
  String? _shopName;
  String? _shopId;

  String _paymentMethod = 'cash'; // Espèces par défaut
  final _phoneController = TextEditingController();
  final _notesController = TextEditingController();

  // Liste des méthodes de paiement disponibles avec leurs couleurs de marque
  final List<Map<String, dynamic>> _paymentMethods = [
    {
      'id': 'cash',
      'name': 'Espèces',
      'description': 'Paiement à la livraison',
      'color': const Color(0xFF26A69A),
      'gradient': [const Color(0xFF26A69A), const Color(0xFF00897B)],
      'textColor': Colors.white,
      'icon': Icons.payments_outlined,
      'image': null,
    },
    {
      'id': 'wave',
      'name': 'Wave',
      'description': 'Paiement instantané',
      'color': const Color(0xFF1DC8ED),
      'gradient': [const Color(0xFF1DC8ED), const Color(0xFF0BA5C4)],
      'textColor': Colors.white,
      'icon': Icons.waves,
      'image': 'assets/icons/wave_logo.png',
    },
    {
      'id': 'orange_money',
      'name': 'Orange Money',
      'description': 'Mobile Money Orange',
      'color': const Color(0xFFFF6600),
      'gradient': [const Color(0xFFFF7F2A), const Color(0xFFFF5500)],
      'textColor': Colors.white,
      'icon': Icons.phone_android,
      'image': 'assets/icons/orange_money_logo.png',
    },
    {
      'id': 'moov_money',
      'name': 'Moov Money',
      'description': 'Flooz Moov',
      'color': const Color(0xFF0066B3),
      'gradient': [const Color(0xFF1A7DC4), const Color(0xFF004C8C)],
      'textColor': Colors.white,
      'icon': Icons.phone_iphone,
      'image': 'assets/icons/moov_money_logo.png',
    },
    {
      'id': 'sank_money',
      'name': 'Sank Money',
      'description': 'Paiement Sank',
      'color': const Color(0xFFE30613),
      'gradient': [const Color(0xFFFF1A1A), const Color(0xFFCC0000)],
      'textColor': Colors.white,
      'icon': Icons.account_balance_wallet,
      'image': 'assets/icons/sank_money_logo.png',
    },
    {
      'id': 'ligdi_cash',
      'name': 'Ligdi Cash',
      'description': 'Paiement Ligdi',
      'color': const Color(0xFF7CB342),
      'gradient': [const Color(0xFF8BC34A), const Color(0xFF689F38)],
      'textColor': Colors.white,
      'icon': Icons.monetization_on,
      'image': 'assets/icons/ligdi_cash_logo.png',
    },
  ];

  double _subtotal = 0;
  double _shippingFee = 0;
  double _aldiDeliveryFee = 0;
  double _total = 0;

  // Pour le calcul des frais AlDi
  double? _shopLatitude;
  double? _shopLongitude;

  @override
  void initState() {
    super.initState();
    _loadCartData();
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadCartData() async {
    setState(() => _isLoading = true);

    try {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        // Non connecté - demander connexion pour payer
        if (mounted) {
          _showLoginRequiredDialog();
        }
        return;
      }

      // Transférer le panier local si nécessaire
      await CartService().transferLocalCartToAccount();

      final response = await _supabase
          .from('cart_items')
          .select(
            '*, product:products(id, name, price, stock_quantity, vendor_id, shop:shops(id, name, address, latitude, longitude))',
          )
          .eq('user_id', user.id);

      setState(() {
        _cartItems = List<Map<String, dynamic>>.from(response);
        _calculateTotal();
        _isLoading = false;
      });

      // Récupérer les infos de la boutique pour le retrait
      if (_cartItems.isNotEmpty &&
          _cartItems.first['product']?['shop'] != null) {
        final shop = _cartItems.first['product']['shop'];
        _shopAddress = shop['address'];
        _shopName = shop['name'];
        _shopId = shop['id'];
        // Conversion robuste des coordonnées
        if (shop['latitude'] != null) {
          _shopLatitude = shop['latitude'] is double
              ? shop['latitude'] as double
              : double.tryParse(shop['latitude'].toString());
        }
        if (shop['longitude'] != null) {
          _shopLongitude = shop['longitude'] is double
              ? shop['longitude'] as double
              : double.tryParse(shop['longitude'].toString());
        }
        debugPrint(
          '🏪 Boutique: $_shopName, lat: $_shopLatitude, lng: $_shopLongitude',
        );
      }

      if (_cartItems.isEmpty) {
        context.go('/cart');
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
      setState(() => _isLoading = false);
    }
  }

  void _showLoginRequiredDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Connexion requise'),
        content: const Text(
          'Pour finaliser votre achat et suivre votre commande, vous devez vous connecter ou créer un compte.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              this.context.go('/cart');
            },
            child: const Text('Retour'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              this.context.push('/register');
            },
            child: const Text('Créer un compte'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              this.context.push('/login').then((_) {
                // Après connexion, recharger les données
                if (_supabase.auth.currentUser != null) {
                  _loadCartData();
                }
              });
            },
            child: const Text('Se connecter'),
          ),
        ],
      ),
    );
  }

  void _calculateTotal() {
    _subtotal = _cartItems.fold(0, (sum, item) {
      return sum + (item['quantity'] * item['product']['price']);
    });

    // Calcul des frais selon le mode
    _shippingFee = 0;
    _aldiDeliveryFee = 0;

    if (_deliveryMode == 'aldi_delivery' && _deliveryLocation != null) {
      _calculateAldiDeliveryFee();
    }

    _total = _subtotal + _shippingFee + _aldiDeliveryFee;
  }

  void _calculateAldiDeliveryFee() {
    // Calcul basé sur la distance (Haversine)
    if (_shopLatitude == null ||
        _shopLongitude == null ||
        _deliveryLocation == null) {
      _aldiDeliveryFee = 500; // Frais de base
      return;
    }

    // Formule Haversine
    const double R = 6371; // Rayon de la terre en km
    final lat1 = _shopLatitude! * pi / 180;
    final lat2 = _deliveryLocation!.latitude * pi / 180;
    final dLat = ((_deliveryLocation!.latitude - _shopLatitude!) * pi / 180);
    final dLon = ((_deliveryLocation!.longitude - _shopLongitude!) * pi / 180);

    final a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2);
    final c = 2 * asin(sqrt(a));
    final distance = R * c; // Distance en km

    // Tarification: 500 FCFA de base + 150 FCFA/km
    _aldiDeliveryFee = 500 + (distance * 150).ceil().toDouble();

    // Minimum 500, Maximum 3000 FCFA
    if (_aldiDeliveryFee < 500) _aldiDeliveryFee = 500;
    if (_aldiDeliveryFee > 3000) _aldiDeliveryFee = 3000;
  }

  void _onDeliveryModeChanged(String? mode) {
    if (mode != null) {
      setState(() {
        _deliveryMode = mode;
        _calculateTotal();
      });
    }
  }

  void _onAddressSelected(double latitude, double longitude, String? address) {
    setState(() {
      _deliveryLocation = LocationData(
        latitude: latitude,
        longitude: longitude,
        address: address,
      );
      _calculateTotal(); // Recalculer les frais AlDi
    });
  }

  /// Ouvrir la navigation GPS vers la boutique (OpenStreetMap/Google Maps)
  Future<void> _openNavigationToShop() async {
    // Si coordonnées GPS disponibles
    if (_shopLatitude != null && _shopLongitude != null) {
      // URL Google Maps (plus populaire)
      final googleMapsUrl = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$_shopLatitude,$_shopLongitude&travelmode=walking',
      );

      // URL OpenStreetMap (fallback)
      final osmUrl = Uri.parse(
        'https://www.openstreetmap.org/directions?from=&to=$_shopLatitude,$_shopLongitude&route=walk',
      );

      if (await canLaunchUrl(googleMapsUrl)) {
        await launchUrl(googleMapsUrl, mode: LaunchMode.externalApplication);
        return;
      } else if (await canLaunchUrl(osmUrl)) {
        await launchUrl(osmUrl, mode: LaunchMode.externalApplication);
        return;
      }
    }

    // Fallback sur l'adresse si pas de coordonnées
    if (_shopAddress != null && _shopAddress!.isNotEmpty) {
      final encodedAddress = Uri.encodeComponent(_shopAddress!);
      final googleMapsUrl = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$encodedAddress',
      );

      if (await canLaunchUrl(googleMapsUrl)) {
        await launchUrl(googleMapsUrl, mode: LaunchMode.externalApplication);
        return;
      }
    }

    // Aucune option disponible
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible d\'ouvrir la navigation')),
      );
    }
  }

  Future<void> _placeOrder() async {
    if (!_formKey.currentState!.validate()) return;

    // Vérifier l'adresse de livraison si mode livraison
    if ((_deliveryMode == 'vendor_delivery' ||
            _deliveryMode == 'aldi_delivery') &&
        _deliveryLocation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez sélectionner une adresse de livraison'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isProcessing = true);

    try {
      final user = _supabase.auth.currentUser!;

      // Préparer les items pour la commande (format JSONB)
      final itemsJson = _cartItems.map((item) {
        final itemData = {
          'product_id': item['product']['id'],
          'product_name': item['product']['name'],
          'quantity': item['quantity'],
          'price': item['product']['price'],
          'image_url': item['product']['images']?[0],
        };

        // Ajouter les variantes si elles existent
        if (item['selected_color'] != null &&
            item['selected_color'].toString().isNotEmpty) {
          itemData['selected_color'] = item['selected_color'];
        }
        if (item['selected_size'] != null &&
            item['selected_size'].toString().isNotEmpty) {
          itemData['selected_size'] = item['selected_size'];
        }
        if (item['selected_shoes_size'] != null &&
            item['selected_shoes_size'].toString().isNotEmpty) {
          itemData['selected_shoes_size'] = item['selected_shoes_size'];
        }

        return itemData;
      }).toList();

      // Créer la commande avec les items
      // Récupérer le vendor_id depuis le premier produit
      String? vendorId;
      if (_cartItems.isNotEmpty && _cartItems[0]['product'] != null) {
        vendorId = _cartItems[0]['product']['vendor_id'];
      }

      // Préparer les données de la commande
      final orderData = {
        'customer_id': user.id,
        'vendor_id': vendorId,
        'shop_id': _shopId, // Nécessaire pour le trigger de livraison
        'total_amount': _total,
        'items': itemsJson, // Items au format JSONB
        'delivery_mode':
            _deliveryMode, // pickup, vendor_delivery, aldi_delivery
        'delivery_type': _deliveryMode == 'pickup' ? 'pickup_point' : 'direct',
        'payment_method': _paymentMethod,
        'status': 'preparing', // Paiement confirmé = commande en préparation
      };

      // Ajouter l'adresse de livraison selon le mode
      if (_deliveryMode != 'pickup' && _deliveryLocation != null) {
        // Envoyer l'adresse comme texte simple pour éviter l'erreur JSONB
        // Les coordonnées sont dans des colonnes séparées
        orderData['delivery_address'] =
            _deliveryLocation!.address ?? 'Adresse de livraison';
        orderData['delivery_latitude'] = _deliveryLocation!.latitude;
        orderData['delivery_longitude'] = _deliveryLocation!.longitude;

        // Ajouter les frais de livraison AlDi
        if (_deliveryMode == 'aldi_delivery') {
          orderData['delivery_fee'] = _aldiDeliveryFee;
        }
      } else {
        // Pour le retrait, juste l'adresse texte
        orderData['delivery_address'] = _shopAddress ?? '';
      }

      final orderResponse = await _supabase
          .from('orders')
          .insert(orderData)
          .select()
          .single();

      final orderId = orderResponse['id'];

      // Créer les items de commande avec les variantes sélectionnées
      final orderItems = _cartItems.map((item) {
        final orderItem = {
          'order_id': orderId,
          'product_id': item['product']['id'],
          'quantity': item['quantity'],
          'price': item['product']['price'],
        };

        // Ajouter les variantes si elles existent
        if (item['selected_color'] != null &&
            item['selected_color'].toString().isNotEmpty) {
          orderItem['selected_color'] = item['selected_color'];
        }
        if (item['selected_size'] != null &&
            item['selected_size'].toString().isNotEmpty) {
          orderItem['selected_size'] = item['selected_size'];
        }
        if (item['selected_shoes_size'] != null &&
            item['selected_shoes_size'].toString().isNotEmpty) {
          orderItem['selected_shoes_size'] = item['selected_shoes_size'];
        }

        return orderItem;
      }).toList();

      await _supabase.from('order_items').insert(orderItems);

      // Créer le paiement
      await _supabase.from('payments').insert({
        'order_id': orderId,
        'user_id': user.id,
        'amount': _total,
        'payment_method': _paymentMethod,
        'status': 'pending', // pending, completed, ou failed
      });

      // Si livraison AlDi, vérifier/créer l'assignation pour les livreurs
      // Note: Le trigger SQL crée normalement l'assignation automatiquement
      // Ce code est un fallback au cas où le trigger ne serait pas actif
      if (_deliveryMode == 'aldi_delivery') {
        // Vérifier si le trigger a déjà créé l'assignation
        final existingAssignment = await _supabase
            .from('delivery_assignments')
            .select('id')
            .eq('order_id', orderId)
            .maybeSingle();

        if (existingAssignment == null) {
          // Créer manuellement si le trigger n'a pas fonctionné
          await _supabase.from('delivery_assignments').insert({
            'order_id': orderId,
            'status': 'pending',
            'pickup_latitude': _shopLatitude,
            'pickup_longitude': _shopLongitude,
            'pickup_address': _shopAddress,
            'delivery_latitude': _deliveryLocation?.latitude,
            'delivery_longitude': _deliveryLocation?.longitude,
            'delivery_address': _deliveryLocation?.address,
            'delivery_fee': _aldiDeliveryFee,
            'estimated_duration_minutes': 30,
          });
          debugPrint(
            '✅ Delivery assignment créé manuellement pour commande $orderId',
          );
        } else {
          debugPrint(
            '✅ Delivery assignment créé par trigger pour commande $orderId',
          );
        }
      }

      // Vider le panier
      await _supabase.from('cart_items').delete().eq('user_id', user.id);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Commande créée avec succès!'),
            backgroundColor: Colors.green,
          ),
        );
        context.go('/orders');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur lors de la commande: $e')),
        );
      }
    } finally {
      setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Paiement')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Paiement')),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ========== MODE DE RÉCUPÉRATION ==========
              const Text(
                'Mode de récupération',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),

              // Option 1: Retrait en boutique (Gratuit)
              _buildDeliveryOption(
                value: 'pickup',
                icon: Icons.store,
                title: 'Retrait en boutique',
                subtitle: 'Gratuit - Récupérez vous-même',
                color: Colors.green,
              ),
              const SizedBox(height: 8),

              // Option 2: Livraison par le vendeur
              _buildDeliveryOption(
                value: 'vendor_delivery',
                icon: Icons.delivery_dining,
                title: 'Livraison vendeur',
                subtitle: 'Frais à convenir avec le vendeur',
                color: AppTheme.primaryColor,
              ),
              const SizedBox(height: 8),

              // Option 3: Livreur AlDi (avec tarif fixe)
              _buildDeliveryOption(
                value: 'aldi_delivery',
                icon: Icons.local_shipping,
                title: 'Livreur AlDi',
                subtitle: _aldiDeliveryFee > 0
                    ? '${_aldiDeliveryFee.toInt()} FCFA - Suivi GPS en temps réel'
                    : 'Tarif calculé selon distance',
                color: Colors.blue,
                badge: 'SUIVI GPS',
              ),

              const SizedBox(height: 24),

              // ========== ADRESSE DE LIVRAISON (Auto-détectée) ==========
              if (_deliveryMode == 'vendor_delivery' ||
                  _deliveryMode == 'aldi_delivery') ...[
                AutoLocationWidget(
                  label: 'Votre adresse de livraison',
                  description:
                      'Position détectée automatiquement (non modifiable)',
                  onLocationDetected: _onAddressSelected,
                  markerIcon: Icons.home,
                  markerColor: AppTheme.primaryColor,
                  mapHeight: 120,
                ),

                // Info supplémentaire pour AlDi
                if (_deliveryMode == 'aldi_delivery') ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blue.withOpacity(0.3)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.gps_fixed,
                              color: Colors.blue[700],
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Suivi en temps réel de votre livraison',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.blue,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(
                              Icons.security,
                              color: Colors.blue[700],
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Paiement sécurisé, libéré après confirmation de réception',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.blue,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
              ],

              // ========== ADRESSE DE LA BOUTIQUE (pour retrait) ==========
              if (_deliveryMode == 'pickup') ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.green.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.store,
                              color: Colors.green,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'Votre adresse de retrait',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.green.withOpacity(0.2),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.location_on,
                                  color: Colors.green.shade700,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _shopName ?? 'Boutique du vendeur',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_shopAddress != null &&
                                _shopAddress!.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Padding(
                                padding: const EdgeInsets.only(left: 26),
                                child: Text(
                                  _shopAddress!,
                                  style: TextStyle(
                                    color: Colors.grey.shade600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.blue.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              color: Colors.blue.shade600,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Coordonnez le retrait avec le vendeur via le chat après la commande',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.blue,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // ========== MÉTHODE DE PAIEMENT ==========
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.payment_rounded,
                      color: AppTheme.primaryColor,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Méthode de paiement',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Choisissez comment payer',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.lock, size: 12, color: Colors.green),
                        SizedBox(width: 4),
                        Text(
                          'Sécurisé',
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.green,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Grille de sélection moderne 2x3
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  childAspectRatio: 0.95,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemCount: _paymentMethods.length,
                itemBuilder: (context, index) {
                  final method = _paymentMethods[index];
                  final isSelected = _paymentMethod == method['id'];
                  final gradientColors = method['gradient'] as List<Color>;

                  return GestureDetector(
                    onTap: () => setState(() => _paymentMethod = method['id']),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      decoration: BoxDecoration(
                        gradient: isSelected
                            ? LinearGradient(
                                colors: gradientColors,
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              )
                            : null,
                        color: isSelected ? null : Colors.grey[100],
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? gradientColors[0]
                              : Colors.grey[300]!,
                          width: isSelected ? 2 : 1,
                        ),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: gradientColors[0].withOpacity(0.4),
                                  blurRadius: 8,
                                  offset: const Offset(0, 4),
                                ),
                              ]
                            : null,
                      ),
                      child: Stack(
                        children: [
                          // Coche de sélection
                          if (isSelected)
                            Positioned(
                              top: 6,
                              right: 6,
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.check_circle,
                                  size: 14,
                                  color: gradientColors[0],
                                ),
                              ),
                            ),
                          // Contenu
                          Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                // Logo ou Icône
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? Colors.white
                                        : (method['color'] as Color)
                                              .withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(10),
                                    boxShadow: method['image'] != null
                                        ? [
                                            BoxShadow(
                                              color: Colors.black.withOpacity(
                                                0.1,
                                              ),
                                              blurRadius: 4,
                                              offset: const Offset(0, 2),
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: method['image'] != null
                                        ? Image.asset(
                                            method['image'] as String,
                                            fit: BoxFit.contain,
                                            errorBuilder: (_, __, ___) => Icon(
                                              method['icon'] as IconData,
                                              size: 24,
                                              color: isSelected
                                                  ? method['color']
                                                  : method['color'],
                                            ),
                                          )
                                        : Icon(
                                            method['icon'] as IconData,
                                            size: 24,
                                            color: isSelected
                                                ? method['color']
                                                : method['color'],
                                          ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  method['name'],
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                    color: isSelected
                                        ? method['textColor']
                                        : Colors.black87,
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  method['description'],
                                  style: TextStyle(
                                    fontSize: 8,
                                    color: isSelected
                                        ? (method['textColor'] as Color)
                                              .withOpacity(0.8)
                                        : Colors.grey[600],
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: 16),

              // Numéro de téléphone (seulement pour mobile money)
              if (_paymentMethod != 'cash')
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    labelText: 'Numéro de téléphone pour le paiement',
                    prefixIcon: Icon(Icons.phone),
                  ),
                  validator: (value) {
                    if (_paymentMethod != 'cash' &&
                        (value == null || value.isEmpty)) {
                      return 'Numéro requis';
                    }
                    return null;
                  },
                ),
              if (_paymentMethod == 'cash')
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.teal.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.teal.withOpacity(0.3)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, color: Colors.teal[700]),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _deliveryMode == 'pickup'
                              ? 'Vous paierez en espèces lors du retrait'
                              : 'Vous paierez en espèces lors de la livraison',
                          style: const TextStyle(color: Colors.teal),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 24),

              // ========== NOTES ==========
              const Text(
                'Notes (optionnel)',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesController,
                maxLines: 2,
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  hintText: _deliveryMode == 'pickup'
                      ? 'Heure de retrait souhaitée...'
                      : 'Instructions de livraison...',
                ),
              ),
              const SizedBox(height: 24),

              // ========== PUBLICITÉ ==========
              const AdBannerWidget(
                placement: 'checkout',
                height: 80,
                margin: EdgeInsets.only(bottom: 16),
              ),

              // ========== RÉCAPITULATIF ==========
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Récapitulatif',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Divider(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('${_cartItems.length} article(s)'),
                        Text('${_subtotal.toInt()} FCFA'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              _deliveryMode == 'pickup'
                                  ? Icons.store
                                  : _deliveryMode == 'aldi_delivery'
                                  ? Icons.local_shipping
                                  : Icons.delivery_dining,
                              size: 16,
                              color: Colors.grey,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _deliveryMode == 'pickup'
                                  ? 'Retrait'
                                  : _deliveryMode == 'aldi_delivery'
                                  ? 'Livreur AlDi'
                                  : 'Livraison vendeur',
                            ),
                          ],
                        ),
                        Text(
                          _deliveryMode == 'pickup'
                              ? 'Gratuit'
                              : _deliveryMode == 'aldi_delivery'
                              ? '${_aldiDeliveryFee.toInt()} FCFA'
                              : 'À convenir',
                          style: TextStyle(
                            color: _deliveryMode == 'pickup'
                                ? Colors.green
                                : _deliveryMode == 'aldi_delivery'
                                ? Colors.blue
                                : Colors.grey,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Total',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${_total.toInt()} FCFA',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).primaryColor,
                          ),
                        ),
                      ],
                    ),
                    if (_deliveryMode == 'vendor_delivery')
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          '* Frais de livraison à convenir avec le vendeur',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[600],
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    if (_deliveryMode == 'aldi_delivery')
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(
                          children: [
                            Icon(
                              Icons.verified,
                              size: 14,
                              color: Colors.blue[700],
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Livraison assurée par un livreur certifié AlDi',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.blue[700],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ElevatedButton(
            onPressed: _isProcessing ? null : _placeOrder,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _isProcessing
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : const Text(
                    'Confirmer la commande',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildDeliveryOption({
    required String value,
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    String? badge,
  }) {
    final isSelected = _deliveryMode == value;

    return InkWell(
      onTap: () => _onDeliveryModeChanged(value),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? color : Colors.grey.shade300,
            width: isSelected ? 2 : 1,
          ),
          color: isSelected ? color.withOpacity(0.05) : null,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isSelected ? color : null,
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            badge,
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ],
              ),
            ),
            Radio<String>(
              value: value,
              groupValue: _deliveryMode,
              onChanged: _onDeliveryModeChanged,
              activeColor: color,
            ),
          ],
        ),
      ),
    );
  }
}
