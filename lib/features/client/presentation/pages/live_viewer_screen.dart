import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yiika_app/core/services/live_stream_service.dart';
import 'package:yiika_app/core/services/agora_service.dart';
import 'package:yiika_app/core/services/cart_service.dart';

/// Écran de visionnage d'un live stream avec Agora
/// Style TikTok Shop : achat en temps réel pendant le live
class LiveViewerScreen extends StatefulWidget {
  final String streamId;

  const LiveViewerScreen({
    super.key,
    required this.streamId,
  });

  @override
  State<LiveViewerScreen> createState() => _LiveViewerScreenState();
}

class _LiveViewerScreenState extends State<LiveViewerScreen> {
  final _supabase = Supabase.instance.client;
  final _liveService = LiveStreamService();
  final _agoraService = AgoraService();
  final _cartService = CartService();
  final _messageController = TextEditingController();

  Map<String, dynamic>? _streamData;
  RealtimeChannel? _realtimeChannel;
  bool _isLoading = true;
  bool _isConnected = false;
  int _viewerCount = 0;
  int? _broadcasterUid;
  String? _errorMessage;
  
  // ===== NOUVEAUTÉS TIKTOK SHOP =====
  List<Map<String, dynamic>> _liveProducts = []; // Produits du live
  Map<String, dynamic>? _featuredProduct; // Produit mis en avant
  bool _showProductsPanel = false; // Afficher le panneau produits
  List<Map<String, dynamic>> _chatMessages = []; // Messages du chat
  int _cartItemCount = 0; // Nombre d'articles dans le panier
  RealtimeChannel? _chatBroadcastChannel; // Pour envoyer des messages au vendeur
  RealtimeChannel? _productChannel; // Pour recevoir les produits mis en avant
  
  // ===== TRACKING VISIONNAGE =====
  DateTime? _watchStartTime; // Heure de début de visionnage
  int _watchDurationSeconds = 0; // Durée de visionnage

  @override
  void initState() {
    super.initState();
    _watchStartTime = DateTime.now(); // Début du tracking
    _liveService.joinLive(widget.streamId); // Enregistrer l'entrée dans le live
    _initLiveStream();
    _loadLiveProducts();
    _loadCartCount();
    _setupChatListener();
    _setupChatBroadcast();
    _subscribeToFeaturedProducts();
  }

  @override
  void dispose() {
    // Calculer et enregistrer la durée de visionnage
    if (_watchStartTime != null) {
      _watchDurationSeconds = DateTime.now().difference(_watchStartTime!).inSeconds;
      _liveService.leaveLive(widget.streamId, _watchDurationSeconds);
    }
    _realtimeChannel?.unsubscribe();
    _chatBroadcastChannel?.unsubscribe();
    _productChannel?.unsubscribe();
    _messageController.dispose();
    _agoraService.leaveChannel();
    super.dispose();
  }
  
  /// Helper pour récupérer l'URL de l'image d'un produit
  String? _getProductImageUrl(Map<String, dynamic> product) {
    final rawImages = product['image_urls'] ?? product['images'];
    if (rawImages is List && rawImages.isNotEmpty) {
      return rawImages[0]?.toString();
    } else if (rawImages is String && rawImages.isNotEmpty) {
      if (rawImages.startsWith('{') && rawImages.endsWith('}')) {
        final cleaned = rawImages.substring(1, rawImages.length - 1);
        if (cleaned.isNotEmpty) {
          return cleaned.split(',').first.replaceAll('"', '');
        }
      } else {
        return rawImages;
      }
    }
    return product['image_url'];
  }
  
  // Configurer le broadcast pour envoyer des messages au vendeur
  void _setupChatBroadcast() {
    _chatBroadcastChannel = _supabase.channel('live_chat_${widget.streamId}');
    _chatBroadcastChannel?.subscribe();
  }
  
  // ===== S'ABONNER AUX PRODUITS MIS EN AVANT PAR LE VENDEUR =====
  void _subscribeToFeaturedProducts() {
    _productChannel = _supabase.channel('live_products_${widget.streamId}')
      ..onBroadcast(
        event: 'featured_product',
        callback: (payload) {
          if (mounted && payload['product'] != null) {
            setState(() {
              _featuredProduct = Map<String, dynamic>.from(payload['product']);
            });
            
            // Notification visuelle
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    const Icon(Icons.star, color: Colors.white),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '🔥 ${_featuredProduct!['name']} mis en avant!',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                backgroundColor: Colors.orange,
                duration: const Duration(seconds: 3),
                action: SnackBarAction(
                  label: 'Voir',
                  textColor: Colors.white,
                  onPressed: () => _showProductDetails(_featuredProduct!),
                ),
              ),
            );
            
            // Ajouter au chat
            _chatMessages.add({
              'sender': '📦 Vendeur',
              'message': 'Regardez ce produit: ${_featuredProduct!['name']}',
              'isSystem': true,
            });
          }
        },
      )
      ..subscribe();
  }
  
  // Charger les produits du live
  Future<void> _loadLiveProducts() async {
    try {
      // D'abord, récupérer le vendor_id du live
      final streamData = await _liveService.getLiveStreamDetails(widget.streamId);
      if (streamData == null) return;
      
      final vendorId = streamData['vendor_id'];
      
      // Récupérer les produits du vendeur (les plus récents/populaires)
      final products = await _supabase
          .from('products')
          .select('*, shop:shops(id, name, logo_url)')
          .eq('vendor_id', vendorId)
          .eq('is_active', true)
          .order('created_at', ascending: false)
          .limit(10);
      
      if (mounted) {
        setState(() {
          _liveProducts = List<Map<String, dynamic>>.from(products);
          if (_liveProducts.isNotEmpty) {
            _featuredProduct = _liveProducts.first;
          }
        });
      }
    } catch (e) {
      debugPrint('Error loading live products: $e');
    }
  }
  
  // Charger le nombre d'articles dans le panier
  void _loadCartCount() {
    if (mounted) {
      setState(() => _cartItemCount = _cartService.itemCount);
    }
  }
  
  // Configurer l'écoute du chat en temps réel
  void _setupChatListener() {
    // Messages système de bienvenue
    _chatMessages = [
      {'sender': '🎉 Système', 'message': 'Bienvenue dans ce live!', 'isSystem': true},
      {'sender': '💡 Conseil', 'message': 'Cliquez sur un produit pour l\'acheter', 'isSystem': true},
    ];
  }

  Future<void> _initLiveStream() async {
    try {
      // Charger les données du stream
      final streamData = await _liveService.getLiveStreamDetails(widget.streamId);
      if (streamData == null || !mounted) {
        setState(() {
          _errorMessage = 'Live introuvable';
          _isLoading = false;
        });
        return;
      }

      // Vérifier si le live est en cours
      if (streamData['is_live'] != true) {
        setState(() {
          _errorMessage = 'Ce live est terminé';
          _isLoading = false;
        });
        return;
      }

      setState(() {
        _streamData = streamData;
        _viewerCount = streamData['viewer_count'] as int? ?? 0;
      });

      // S'abonner aux mises à jour Realtime
      _subscribeToUpdates();

      // Rejoindre le canal Agora
      await _joinAgoraChannel();

      setState(() => _isLoading = false);
    } catch (e) {
      setState(() {
        _errorMessage = 'Erreur de connexion: $e';
        _isLoading = false;
      });
    }
  }

  void _subscribeToUpdates() {
    _realtimeChannel = _liveService.subscribeToLiveStream(
      widget.streamId,
      (update) {
        if (mounted) {
          setState(() {
            _viewerCount = update['viewer_count'] as int? ?? 0;
            // Si le live se termine, afficher un message
            if (update['is_live'] == false) {
              _showLiveEndedDialog();
            }
          });
        }
      },
    );
  }

  void _setupAgoraCallbacks() {
    _agoraService.onUserJoined = (uid) {
      if (mounted) {
        setState(() {
          _broadcasterUid = uid;
          _isConnected = true;
        });
      }
    };

    _agoraService.onUserOffline = (uid) {
      if (mounted && uid == _broadcasterUid) {
        setState(() {
          _broadcasterUid = null;
        });
      }
    };

    _agoraService.onError = (error) {
      debugPrint('Erreur Agora viewer: $error');
    };
  }

  Future<void> _joinAgoraChannel() async {
    if (!_agoraService.isConfigured) {
      setState(() => _errorMessage = 'Streaming non disponible');
      return;
    }

    _setupAgoraCallbacks();

    final channelName = 'yiika_live_${widget.streamId}';
    final success = await _agoraService.joinChannelAsAudience(
      channelName: channelName,
    );

    if (success && mounted) {
      setState(() => _isConnected = true);
    }
  }

  void _showLiveEndedDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Live terminé'),
        content: const Text('Le vendeur a arrêté le live.'),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              Navigator.of(context).pop();
            },
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(color: Colors.orange),
              const SizedBox(height: 16),
              Text(
                'Connexion au live...',
                style: TextStyle(color: Colors.grey[400]),
              ),
            ],
          ),
        ),
      );
    }

    if (_errorMessage != null) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.videocam_off, size: 64, color: Colors.white38),
              const SizedBox(height: 16),
              Text(
                _errorMessage!,
                style: const TextStyle(color: Colors.white70, fontSize: 16),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                ),
                child: const Text('Retour'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // Zone vidéo
            Positioned.fill(
              child: _buildVideoView(),
            ),

            // Header avec informations
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _buildHeader(),
            ),
            
            // === PRODUIT EN AVANT (flottant) ===
            if (_featuredProduct != null)
              Positioned(
                right: 12,
                top: 140,
                child: _buildFeaturedProductCard(),
              ),
            
            // === BOUTONS D'ACTION À DROITE ===
            Positioned(
              right: 12,
              bottom: 250,
              child: _buildActionButtons(),
            ),

            // Chat overlay (bas de l'écran)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: _buildChatOverlay(),
            ),
            
            // === PANNEAU PRODUITS (style TikTok) ===
            if (_showProductsPanel)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: _buildProductsPanel(),
              ),
          ],
        ),
      ),
    );
  }
  
  // === PRODUIT MIS EN AVANT (FLOATING CARD) - TIKTOK SHOP STYLE ===
  Widget _buildFeaturedProductCard() {
    if (_featuredProduct == null) return const SizedBox.shrink();
    
    final product = _featuredProduct!;
    final price = (product['price'] ?? 0).toDouble();
    final promoPrice = product['promo_price']?.toDouble();
    final imageUrl = _getProductImageUrl(product);
    
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutBack,
      width: 160,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.orange.withOpacity(0.5), width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.orange.withOpacity(0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Badge "EN DIRECT"
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.red,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                const Text(
                  'EN AVANT',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 8,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          // Image produit (cliquable pour détails)
          GestureDetector(
            onTap: () => _showProductDetails(product),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: imageUrl != null
                  ? Image.network(
                      imageUrl,
                      height: 80,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        height: 80,
                        color: Colors.grey[200],
                        child: const Icon(Icons.image, color: Colors.grey),
                      ),
                    )
                  : Container(
                      height: 80,
                      color: Colors.grey[200],
                      child: const Icon(Icons.image, color: Colors.grey),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          // Nom du produit
          GestureDetector(
            onTap: () => _showProductDetails(product),
            child: Text(
              product['name'] ?? 'Produit',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 6),
          // Prix
          Text(
            '${(promoPrice ?? price).toStringAsFixed(0)} F',
            style: const TextStyle(
              color: Colors.red,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          if (promoPrice != null)
            Text(
              '${price.toStringAsFixed(0)} F',
              style: const TextStyle(
                color: Colors.grey,
                fontSize: 10,
                decoration: TextDecoration.lineThrough,
              ),
            ),
          const SizedBox(height: 8),
          // === GROS BOUTON ACHETER EN 1 CLIC ===
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _quickBuy(product),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                elevation: 4,
              ),
              icon: const Icon(Icons.shopping_bag, size: 16),
              label: const Text(
                'ACHETER',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
  
  // === BOUTONS D'ACTION À DROITE ===
  Widget _buildActionButtons() {
    return Column(
      children: [
        // Panier
        _buildActionButton(
          icon: Icons.shopping_cart,
          label: _cartItemCount > 0 ? '$_cartItemCount' : null,
          color: Colors.orange,
          onTap: () => context.push('/cart'),
        ),
        const SizedBox(height: 12),
        // Voir tous les produits
        _buildActionButton(
          icon: Icons.grid_view,
          label: '${_liveProducts.length}',
          onTap: () => setState(() => _showProductsPanel = !_showProductsPanel),
        ),
        const SizedBox(height: 12),
        // Partager
        _buildActionButton(
          icon: Icons.share,
          onTap: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Lien copié!')),
            );
          },
        ),
      ],
    );
  }
  
  Widget _buildActionButton({
    required IconData icon,
    String? label,
    Color? color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color ?? Colors.black.withOpacity(0.5),
          shape: BoxShape.circle,
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Icon(icon, color: Colors.white, size: 24),
            if (label != null)
              Positioned(
                top: -8,
                right: -8,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: Colors.red,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
  
  // === PANNEAU PRODUITS (STYLE TIKTOK SHOP) ===
  Widget _buildProductsPanel() {
    return Container(
      height: MediaQuery.of(context).size.height * 0.5,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Handle
          Container(
            margin: const EdgeInsets.symmetric(vertical: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Produits du live (${_liveProducts.length})',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _showProductsPanel = false),
                ),
              ],
            ),
          ),
          const Divider(),
          // Liste des produits
          Expanded(
            child: _liveProducts.isEmpty
                ? const Center(
                    child: Text('Aucun produit disponible'),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _liveProducts.length,
                    itemBuilder: (context, index) {
                      final product = _liveProducts[index];
                      return _buildProductListItem(product);
                    },
                  ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildProductListItem(Map<String, dynamic> product) {
    final price = (product['price'] ?? 0).toDouble();
    final promoPrice = product['promo_price']?.toDouble();
    final imageUrl = _getProductImageUrl(product);
    
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Row(
        children: [
          // Image
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: imageUrl != null
                ? Image.network(
                    imageUrl,
                    width: 70,
                    height: 70,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      width: 70,
                      height: 70,
                      color: Colors.grey[200],
                      child: const Icon(Icons.image),
                    ),
                  )
                : Container(
                    width: 70,
                    height: 70,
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
                  product['name'] ?? 'Produit',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      '${(promoPrice ?? price).toStringAsFixed(0)} F',
                      style: const TextStyle(
                        color: Colors.red,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    if (promoPrice != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        '${price.toStringAsFixed(0)} F',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          // Bouton acheter
          ElevatedButton(
            onPressed: () => _addToCart(product),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            child: const Text('Ajouter'),
          ),
        ],
      ),
    );
  }
  
  // === ACHAT RAPIDE EN 1 CLIC (TikTok Shop Style) ===
  Future<void> _quickBuy(Map<String, dynamic> product) async {
    final user = _supabase.auth.currentUser;
    
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Connectez-vous pour acheter'),
          action: SnackBarAction(
            label: 'Connexion',
            onPressed: () => context.push('/login'),
          ),
        ),
      );
      return;
    }
    
    try {
      await _cartService.addToCart(
        productId: product['id'],
        product: product,
        quantity: 1,
      );
      _loadCartCount();
      
      if (mounted) {
        // Feedback visuel plus impactant
        showDialog(
          context: context,
          barrierDismissible: true,
          barrierColor: Colors.black54,
          builder: (ctx) => Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 400),
              builder: (_, value, child) => Transform.scale(
                scale: value,
                child: child,
              ),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.orange.withOpacity(0.4),
                      blurRadius: 20,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: const BoxDecoration(
                        color: Colors.green,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check,
                        color: Colors.white,
                        size: 40,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Ajouté au panier !',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      product['name'] ?? 'Produit',
                      style: TextStyle(
                        color: Colors.grey[600],
                        fontSize: 14,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Continuer'),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            context.push('/cart');
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.orange,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.shopping_cart, size: 18),
                          label: const Text('Commander'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        
        // Fermer automatiquement après 2 secondes
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted && Navigator.canPop(context)) {
            Navigator.of(context, rootNavigator: true).pop();
          }
        });
        
        // Ajouter un message dans le chat
        setState(() {
          _chatMessages.add({
            'sender': '🛒',
            'message': 'Vous avez ajouté "${product['name']}" au panier',
            'isSystem': true,
          });
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
  
  // === AJOUTER AU PANIER ===
  Future<void> _addToCart(Map<String, dynamic> product) async {
    final user = _supabase.auth.currentUser;
    
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Connectez-vous pour ajouter au panier'),
          action: SnackBarAction(
            label: 'Connexion',
            onPressed: () => context.push('/login'),
          ),
        ),
      );
      return;
    }
    
    try {
      await _cartService.addToCart(
        productId: product['id'],
        product: product,
        quantity: 1,
      );
      _loadCartCount();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${product['name']} ajouté au panier'),
            backgroundColor: Colors.green,
            action: SnackBarAction(
              label: 'Voir',
              textColor: Colors.white,
              onPressed: () => context.push('/cart'),
            ),
          ),
        );
        
        // Ajouter un message dans le chat
        setState(() {
          _chatMessages.add({
            'sender': '🛒',
            'message': 'Vous avez ajouté "${product['name']}" au panier',
            'isSystem': true,
          });
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    }
  }
  
  // === AFFICHER LES DÉTAILS DU PRODUIT ===
  void _showProductDetails(Map<String, dynamic> product) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _buildProductDetailsSheet(product),
    );
  }
  
  Widget _buildProductDetailsSheet(Map<String, dynamic> product) {
    final price = (product['price'] ?? 0).toDouble();
    final promoPrice = product['promo_price']?.toDouble();
    final imageUrl = product['images']?[0] ?? product['image_url'];
    
    return Container(
      height: MediaQuery.of(context).size.height * 0.7,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Handle
          Container(
            margin: const EdgeInsets.symmetric(vertical: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Image
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: imageUrl != null
                        ? Image.network(
                            imageUrl,
                            height: 200,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          )
                        : Container(
                            height: 200,
                            color: Colors.grey[200],
                            child: const Icon(Icons.image, size: 64),
                          ),
                  ),
                  const SizedBox(height: 16),
                  // Nom
                  Text(
                    product['name'] ?? 'Produit',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Prix
                  Row(
                    children: [
                      Text(
                        '${(promoPrice ?? price).toStringAsFixed(0)} F',
                        style: const TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                          fontSize: 24,
                        ),
                      ),
                      if (promoPrice != null) ...[
                        const SizedBox(width: 12),
                        Text(
                          '${price.toStringAsFixed(0)} F',
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 16,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.red,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '-${((1 - promoPrice / price) * 100).toStringAsFixed(0)}%',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Description
                  Text(
                    product['description'] ?? 'Aucune description disponible',
                    style: TextStyle(
                      color: Colors.grey[700],
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Boutons
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.grey.withOpacity(0.2),
                  blurRadius: 10,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      context.push('/product/${product['id']}');
                    },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: const BorderSide(color: Colors.orange),
                    ),
                    child: const Text('Voir détails'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      _addToCart(product);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.orange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: const Text('Ajouter au panier'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoView() {
    // Si on a un broadcaster et qu'on est connecté
    if (_isConnected && _broadcasterUid != null) {
      return _agoraService.buildRemoteVideoView(_broadcasterUid!);
    }

    // En attente de connexion
    return Container(
      color: Colors.grey[900],
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!_isConnected)
              const CircularProgressIndicator(color: Colors.orange)
            else
              Icon(Icons.videocam_outlined, size: 64, color: Colors.grey[700]),
            const SizedBox(height: 16),
            Text(
              _isConnected 
                  ? 'En attente du vendeur...' 
                  : 'Connexion en cours...',
              style: TextStyle(color: Colors.grey[500], fontSize: 16),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final vendor = _streamData?['vendor'] as Map<String, dynamic>?;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withOpacity(0.7),
            Colors.transparent,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Bouton retour
              IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 8),

              // LIVE badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.red,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      'LIVE',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              // Viewer count
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.6),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.visibility, color: Colors.white, size: 14),
                    const SizedBox(width: 4),
                    Text(
                      '$_viewerCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),

              const Spacer(),

              // Bouton signaler
              IconButton(
                icon: const Icon(Icons.flag_outlined, color: Colors.white70),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Signalement envoyé')),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Titre
          Text(
            _streamData?['title'] ?? 'Live',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),

          // Vendeur
          if (vendor != null)
            GestureDetector(
              onTap: () {
                // TODO: Naviguer vers le profil vendeur
              },
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: Colors.orange,
                      backgroundImage: vendor['avatar_url'] != null
                          ? NetworkImage(vendor['avatar_url'])
                          : null,
                      child: vendor['avatar_url'] == null
                          ? Text(
                              (vendor['full_name'] ?? 'V')[0].toUpperCase(),
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.white,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      vendor['full_name'] ?? vendor['shop_name'] ?? 'Vendeur',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.9),
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.orange,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'Suivre',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildChatOverlay() {
    return Container(
      height: 200,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.black.withOpacity(0.8),
          ],
        ),
      ),
      child: Column(
        children: [
          // Messages du chat
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              reverse: true, // Nouveaux messages en bas
              itemCount: _chatMessages.length,
              itemBuilder: (context, index) {
                final msg = _chatMessages[_chatMessages.length - 1 - index];
                return _buildChatMessage(
                  msg['sender'] ?? 'Anonyme',
                  msg['message'] ?? '',
                  isSystem: msg['isSystem'] == true,
                );
              },
            ),
          ),

          // Input pour envoyer un message
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                // Réactions rapides
                GestureDetector(
                  onTap: () => _sendReaction('❤️'),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.8),
                      shape: BoxShape.circle,
                    ),
                    child: const Text('❤️', style: TextStyle(fontSize: 18)),
                  ),
                ),
                const SizedBox(width: 8),
                
                // Input message
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Poser une question...',
                      hintStyle: TextStyle(color: Colors.grey[500]),
                      filled: true,
                      fillColor: Colors.black.withOpacity(0.6),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  decoration: const BoxDecoration(
                    color: Colors.orange,
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    icon: const Icon(Icons.send, color: Colors.white, size: 20),
                    onPressed: _sendMessage,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatMessage(String sender, String message, {bool isSystem = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: isSystem 
                  ? Colors.grey.withOpacity(0.6)
                  : Colors.orange.withOpacity(0.8),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              sender,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              message,
              style: TextStyle(
                color: isSystem ? Colors.grey[400] : Colors.white, 
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _sendMessage() {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    
    final user = _supabase.auth.currentUser;
    final senderName = user?.userMetadata?['full_name'] ?? 'Client';

    // Ajouter à l'affichage local
    setState(() {
      _chatMessages.add({
        'sender': senderName,
        'message': text,
        'isSystem': false,
      });
    });
    
    _messageController.clear();
    
    // 🔥 ENVOYER AU VENDEUR VIA BROADCAST
    _chatBroadcastChannel?.sendBroadcastMessage(
      event: 'message',
      payload: {
        'sender': senderName,
        'message': text,
        'timestamp': DateTime.now().toIso8601String(),
      },
    );
  }

  void _sendReaction(String emoji) {
    final user = _supabase.auth.currentUser;
    final senderName = user?.userMetadata?['full_name'] ?? 'Client';
    
    setState(() {
      _chatMessages.add({
        'sender': '💕',
        'message': emoji,
        'isSystem': true,
      });
    });
    
    // Envoyer la réaction au vendeur aussi
    _chatBroadcastChannel?.sendBroadcastMessage(
      event: 'message',
      payload: {
        'sender': senderName,
        'message': emoji,
        'timestamp': DateTime.now().toIso8601String(),
      },
    );
  }
}
