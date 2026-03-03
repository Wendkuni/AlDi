import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/services/cart_service.dart';
import '../../../../core/widgets/login_required_dialog.dart';
import '../../../../core/utils/error_handler.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final _supabase = Supabase.instance.client;
  final _cartService = CartService();
  
  bool _isLoading = true;
  List<Map<String, dynamic>> _cartItems = [];
  double _subtotal = 0;
  double _shippingFee = 1000; // 1000 FCFA par défaut
  double _total = 0;

  @override
  void initState() {
    super.initState();
    _loadCart();
  }

  Future<void> _loadCart() async {
    setState(() => _isLoading = true);
    
    try {
      // Charger le panier (fonctionne pour invités ET utilisateurs connectés)
      await _cartService.loadCart();
      
      setState(() {
        _cartItems = _cartService.items;
        _calculateTotal();
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
      setState(() => _isLoading = false);
    }
  }

  void _calculateTotal() {
    _subtotal = _cartService.subtotal;
    _total = _subtotal + (_cartItems.isNotEmpty ? _shippingFee : 0);
  }

  Future<void> _updateQuantity(String itemId, int newQuantity) async {
    if (newQuantity < 1) return;

    try {
      await _cartService.updateQuantity(itemId, newQuantity);
      
      setState(() {
        _cartItems = _cartService.items;
        _calculateTotal();
      });
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    }
  }

  Future<void> _removeItem(String itemId) async {
    try {
      await _cartService.removeItem(itemId);
      
      setState(() {
        _cartItems = _cartService.items;
        _calculateTotal();
      });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Article retiré du panier'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mon Panier'),
        actions: [
          if (_cartItems.isNotEmpty)
            TextButton(
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Vider le panier'),
                    content: const Text(
                      'Voulez-vous vraiment supprimer tous les articles ?',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Annuler'),
                      ),
                      TextButton(
                        onPressed: () async {
                          await _cartService.clearCart();
                          setState(() {
                            _cartItems = [];
                            _calculateTotal();
                          });
                          if (mounted) Navigator.pop(context);
                        },
                        child: const Text('Vider', style: TextStyle(color: Colors.red)),
                      ),
                    ],
                  ),
                );
              },
              child: const Text('Vider'),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _cartItems.isEmpty
              ? _buildEmptyCart()
              : RefreshIndicator(
                  onRefresh: _loadCart,
                  child: Column(
                    children: [
                      Expanded(
                        child: ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: _cartItems.length,
                          itemBuilder: (context, index) {
                            final item = _cartItems[index];
                            return _buildCartItem(item);
                          },
                        ),
                      ),
                      _buildSummary(),
                    ],
                  ),
                ),
      bottomNavigationBar: _cartItems.isNotEmpty
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ElevatedButton(
                  onPressed: () {
                    // Vérifier si l'utilisateur est connecté
                    final user = _supabase.auth.currentUser;
                    if (user == null) {
                      // Afficher le popup de connexion requise
                      LoginRequiredDialog.show(
                        context,
                        message: 'Connectez-vous pour finaliser votre commande.',
                      );
                    } else {
                      context.push('/checkout');
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'Commander (${_total.toInt()} FCFA)',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildEmptyCart() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.shopping_cart_outlined,
            size: 100,
            color: Colors.grey[400],
          ),
          const SizedBox(height: 16),
          const Text(
            'Votre panier est vide',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w500,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Ajoutez des produits pour commencer',
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => context.go('/home'),
            icon: const Icon(Icons.shopping_bag),
            label: const Text('Continuer vos achats'),
          ),
        ],
      ),
    );
  }

  Widget _buildCartItem(Map<String, dynamic> item) {
    final product = item['product'];
    
    // Parser les URLs d'images (format peut être: List, String PostgreSQL array, ou String simple)
    String? imageUrl;
    final rawImages = product['image_urls'];
    if (rawImages != null) {
      if (rawImages is List && rawImages.isNotEmpty) {
        imageUrl = rawImages.first?.toString();
      } else if (rawImages is String && rawImages.isNotEmpty) {
        // Format PostgreSQL array: {url1,url2}
        if (rawImages.startsWith('{') && rawImages.endsWith('}')) {
          final cleaned = rawImages.substring(1, rawImages.length - 1);
          if (cleaned.isNotEmpty) {
            final urls = cleaned.split(',');
            if (urls.isNotEmpty) {
              imageUrl = urls.first.trim().replaceAll('"', '');
            }
          }
        } else if (rawImages.startsWith('http')) {
          imageUrl = rawImages;
        }
      }
    }
    
    // Stock quantity
    final stockQuantity = product['stock_quantity'] ?? 999;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            // Image
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: imageUrl != null && imageUrl.isNotEmpty
                  ? Image.network(
                      imageUrl,
                      width: 80,
                      height: 80,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          width: 80,
                          height: 80,
                          color: Colors.grey[200],
                          child: const Icon(Icons.image),
                        );
                      },
                    )
                  : Container(
                      width: 80,
                      height: 80,
                      color: Colors.grey[200],
                      child: const Icon(Icons.image),
                    ),
            ),
            const SizedBox(width: 12),
            
            // Détails
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product['name'],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 4),
                  // Afficher les variantes sélectionnées
                  Builder(
                    builder: (context) {
                      final variants = <String>[];
                      if (item['selected_color'] != null && item['selected_color'].toString().isNotEmpty) {
                        variants.add(item['selected_color']);
                      }
                      if (item['selected_size'] != null && item['selected_size'].toString().isNotEmpty) {
                        variants.add('Taille: ${item['selected_size']}');
                      }
                      if (item['selected_shoes_size'] != null && item['selected_shoes_size'].toString().isNotEmpty) {
                        variants.add('Pointure: ${item['selected_shoes_size']}');
                      }
                      if (variants.isEmpty) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          variants.join(' • '),
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).primaryColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      );
                    },
                  ),
                  if (product['vendor'] != null)
                    Text(
                      product['vendor']['name'],
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.grey,
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    '${product['price']} FCFA',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).primaryColor,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 8),
                  
                  // Contrôles de quantité
                  Row(
                    children: [
                      IconButton(
                        onPressed: () {
                          if (item['quantity'] > 1) {
                            _updateQuantity(item['id'], item['quantity'] - 1);
                          }
                        },
                        icon: const Icon(Icons.remove_circle_outline),
                        iconSize: 28,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          '${item['quantity']}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () {
                          if (item['quantity'] < stockQuantity) {
                            _updateQuantity(item['id'], item['quantity'] + 1);
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Stock maximum atteint'),
                                duration: Duration(seconds: 1),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.add_circle_outline),
                        iconSize: 28,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () => _removeItem(item['id']),
                        icon: const Icon(Icons.delete_outline),
                        color: Colors.red,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummary() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        border: Border(
          top: BorderSide(color: Colors.grey[300]!),
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Sous-total'),
              Text(
                '${_subtotal.toInt()} FCFA',
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Frais de livraison'),
              Text(
                '${_shippingFee.toInt()} FCFA',
                style: const TextStyle(fontWeight: FontWeight.w500),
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
        ],
      ),
    );
  }
}
