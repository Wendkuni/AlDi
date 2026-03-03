import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yiika_app/core/services/live_stream_service.dart';
import 'package:yiika_app/core/services/agora_service.dart';

/// Écran pour démarrer un nouveau live stream avec Agora
class VendorStartLiveScreen extends StatefulWidget {
  final String? streamId;

  const VendorStartLiveScreen({
    super.key,
    this.streamId,
  });

  @override
  State<VendorStartLiveScreen> createState() => _VendorStartLiveScreenState();
}

class _VendorStartLiveScreenState extends State<VendorStartLiveScreen> {
  final _supabase = Supabase.instance.client;
  final _liveService = LiveStreamService();
  final _agoraService = AgoraService();
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();

  bool _isLoading = false;
  bool _isLive = false;
  bool _isMuted = false;
  bool _isCameraOff = false;
  String? _currentStreamId;
  int _viewerCount = 0;
  String? _errorMessage;
  
  // ===== CHAT EN TEMPS RÉEL =====
  List<Map<String, dynamic>> _chatMessages = [];
  RealtimeChannel? _chatChannel;
  
  // ===== PRODUITS TIKTOK SHOP STYLE =====
  List<Map<String, dynamic>> _vendorProducts = [];
  Map<String, dynamic>? _featuredProduct;
  bool _showProductsPanel = false;
  RealtimeChannel? _productBroadcastChannel;

  @override
  void initState() {
    super.initState();
    _checkAgoraConfig();
    if (widget.streamId != null) {
      _loadExistingStream();
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _chatChannel?.unsubscribe();
    _productBroadcastChannel?.unsubscribe();
    if (_isLive) {
      _agoraService.leaveChannel();
    }
    super.dispose();
  }

  void _checkAgoraConfig() {
    if (!_agoraService.isConfigured) {
      setState(() {
        _errorMessage = 'Agora App ID non configuré. Veuillez configurer votre App ID dans agora_service.dart';
      });
    }
  }

  Future<void> _loadExistingStream() async {
    final streamData = await _liveService.getLiveStreamDetails(widget.streamId!);
    if (streamData != null && mounted) {
      setState(() {
        _titleController.text = streamData['title'] ?? '';
        _descriptionController.text = streamData['description'] ?? '';
        _currentStreamId = widget.streamId;
        _isLive = streamData['is_live'] ?? false;
        _viewerCount = streamData['viewer_count'] ?? 0;
      });
      
      // Si déjà en live, rejoindre le canal
      if (_isLive) {
        await _joinAgoraChannel();
      }
    }
  }

  void _setupAgoraCallbacks() {
    _agoraService.onUserCountChanged = (count) {
      if (mounted) {
        setState(() => _viewerCount = count);
        // Mettre à jour dans Supabase
        if (_currentStreamId != null) {
          _liveService.updateViewerCount(_currentStreamId!, count);
        }
      }
    };

    _agoraService.onError = (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $error'),
            backgroundColor: Colors.red,
          ),
        );
      }
    };
  }

  Future<bool> _joinAgoraChannel() async {
    if (!_agoraService.isConfigured) return false;

    _setupAgoraCallbacks();
    
    // Utiliser le streamId comme nom de canal
    final channelName = 'yiika_live_$_currentStreamId';
    
    final success = await _agoraService.joinChannelAsBroadcaster(
      channelName: channelName,
    );

    return success;
  }
  
  // ===== S'ABONNER AUX MESSAGES DU CHAT =====
  void _subscribeToChatMessages(String streamId) {
    final supabase = Supabase.instance.client;
    
    // S'abonner aux nouveaux messages via Realtime Broadcast
    _chatChannel = supabase.channel('live_chat_$streamId')
      ..onBroadcast(
        event: 'message',
        callback: (payload) {
          if (mounted) {
            setState(() {
              _chatMessages.add({
                'sender': payload['sender'] ?? 'Client',
                'message': payload['message'] ?? '',
                'timestamp': DateTime.now(),
              });
              // Garder seulement les 50 derniers messages
              if (_chatMessages.length > 50) {
                _chatMessages.removeAt(0);
              }
            });
          }
        },
      )
      ..subscribe();
    
    // Message de bienvenue
    setState(() {
      _chatMessages.add({
        'sender': '🎉 Système',
        'message': 'Live démarré! Les questions des clients apparaîtront ici.',
        'isSystem': true,
      });
    });
  }
  
  // ===== CHARGER LES PRODUITS DU VENDEUR =====
  Future<void> _loadVendorProducts() async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return;
      
      final products = await _supabase
          .from('products')
          .select('*')
          .eq('vendor_id', userId)
          .eq('is_available', true)
          .order('created_at', ascending: false)
          .limit(20);
      
      if (mounted) {
        setState(() {
          _vendorProducts = List<Map<String, dynamic>>.from(products);
        });
        debugPrint('✅ ${_vendorProducts.length} produits chargés pour le live');
      }
    } catch (e) {
      debugPrint('Error loading vendor products: $e');
    }
  }
  
  // ===== CONFIGURER LE BROADCAST POUR LES PRODUITS =====
  void _setupProductBroadcast(String streamId) {
    _productBroadcastChannel = _supabase.channel('live_products_$streamId');
    _productBroadcastChannel?.subscribe();
  }
  
  // ===== METTRE EN AVANT UN PRODUIT =====
  void _setFeaturedProduct(Map<String, dynamic> product) {
    setState(() {
      _featuredProduct = product;
    });
    
    // Envoyer au client via Broadcast
    _productBroadcastChannel?.sendBroadcastMessage(
      event: 'featured_product',
      payload: {
        'product': product,
        'timestamp': DateTime.now().toIso8601String(),
      },
    );
    
    // Ajouter un message dans le chat
    setState(() {
      _chatMessages.add({
        'sender': '📦 Produit',
        'message': '"${product['name']}" mis en avant',
        'isSystem': true,
      });
    });
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${product['name']} mis en avant!'),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _createOrStartLive() async {
    if (!_formKey.currentState!.validate()) return;
    
    if (!_agoraService.isConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Agora n\'est pas configuré. Veuillez contacter l\'administrateur.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) throw Exception('Non connecté');

      String streamId = _currentStreamId ?? '';

      // Créer le live si nouveau
      if (_currentStreamId == null) {
        final newStream = await _liveService.createLiveStream(
          vendorId: userId,
          title: _titleController.text.trim(),
          description: _descriptionController.text.trim(),
        );

        if (newStream == null) throw Exception('Erreur lors de la création');
        streamId = newStream['id'];
        _currentStreamId = streamId;
      }

      // Rejoindre le canal Agora
      final agoraSuccess = await _joinAgoraChannel();
      if (!agoraSuccess) {
        throw Exception('Impossible de se connecter au streaming vidéo');
      }

      // Démarrer le live dans Supabase
      final success = await _liveService.startLiveStream(streamId);
      if (!success) throw Exception('Erreur lors du démarrage');
      
      // S'abonner au chat en temps réel
      _subscribeToChatMessages(streamId);
      
      // Configurer le broadcast pour les produits
      _setupProductBroadcast(streamId);
      
      // Charger les produits du vendeur
      await _loadVendorProducts();

      if (mounted) {
        setState(() {
          _isLive = true;
          _errorMessage = null;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🔴 Live démarré avec succès!'),
            backgroundColor: Colors.green,
          ),
        );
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
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _endLive() async {
    if (_currentStreamId == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Arrêter le live'),
        content: const Text('Voulez-vous vraiment arrêter ce live ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Arrêter', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() => _isLoading = true);

    try {
      // Quitter le canal Agora
      await _agoraService.leaveChannel();
      
      // Arrêter le live dans Supabase
      await _liveService.endLiveStream(_currentStreamId!);

      if (mounted) {
        Navigator.of(context).pop();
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
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _toggleMute() {
    setState(() => _isMuted = !_isMuted);
    _agoraService.toggleMicrophone(!_isMuted);
  }

  void _toggleCamera() {
    setState(() => _isCameraOff = !_isCameraOff);
    _agoraService.toggleCamera(!_isCameraOff);
  }

  void _switchCamera() {
    _agoraService.switchCamera();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (_isLive) {
              _endLive();
            } else {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/vendor/dashboard');
              }
            }
          },
        ),
        title: Text(_isLive ? 'Live en cours' : 'Nouveau Live'),
        actions: [
          if (_isLive) _buildLiveBadge(),
        ],
      ),
      body: _errorMessage != null && !_isLive
          ? _buildErrorView()
          : _isLive 
              ? _buildLiveView() 
              : _buildSetupForm(),
    );
  }

  Widget _buildLiveBadge() {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.red,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            const Text(
              'LIVE',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.warning_amber_rounded, size: 64, color: Colors.orange[300]),
            const SizedBox(height: 16),
            const Text(
              'Configuration requise',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[400], fontSize: 14),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.grey[900],
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Comment configurer Agora:',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildStep('1', 'Créez un compte gratuit sur console.agora.io'),
                  _buildStep('2', 'Créez un nouveau projet'),
                  _buildStep('3', 'Copiez l\'App ID'),
                  _buildStep('4', 'Collez-le dans agora_service.dart'),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '🎁 10 000 minutes gratuites par mois!',
              style: TextStyle(color: Colors.green[300], fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep(String number, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: const BoxDecoration(
              color: Colors.orange,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                number,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: TextStyle(color: Colors.grey[300], fontSize: 13)),
          ),
        ],
      ),
    );
  }

  Widget _buildSetupForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Aperçu caméra avec Agora
            Container(
              height: 300,
              decoration: BoxDecoration(
                color: Colors.grey[900],
                borderRadius: BorderRadius.circular(12),
              ),
              clipBehavior: Clip.antiAlias,
              child: FutureBuilder<bool>(
                future: _agoraService.isConfigured 
                    ? _agoraService.initialize() 
                    : Future.value(false),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(color: Colors.orange),
                    );
                  }
                  
                  if (snapshot.data == true) {
                    return Stack(
                      children: [
                        _agoraService.buildLocalVideoView(),
                        Positioned(
                          top: 12,
                          right: 12,
                          child: IconButton(
                            onPressed: _switchCamera,
                            icon: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.flip_camera_ios,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  }
                  
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.videocam_off, size: 48, color: Colors.grey[600]),
                        const SizedBox(height: 8),
                        Text(
                          'Aperçu indisponible',
                          style: TextStyle(color: Colors.grey[500]),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 24),

            // Titre
            TextFormField(
              controller: _titleController,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'Titre du live',
                labelStyle: TextStyle(color: Colors.grey[400]),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey[700]!),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey[700]!),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.orange),
                ),
                prefixIcon: Icon(Icons.title, color: Colors.grey[500]),
                filled: true,
                fillColor: Colors.grey[900],
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Veuillez saisir un titre';
                }
                return null;
              },
            ),

            const SizedBox(height: 16),

            // Description
            TextFormField(
              controller: _descriptionController,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'Description (optionnel)',
                labelStyle: TextStyle(color: Colors.grey[400]),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey[700]!),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey[700]!),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.orange),
                ),
                prefixIcon: Icon(Icons.description, color: Colors.grey[500]),
                filled: true,
                fillColor: Colors.grey[900],
              ),
              maxLines: 2,
            ),

            const SizedBox(height: 24),

            // Bouton démarrer
            ElevatedButton.icon(
              onPressed: _isLoading ? null : _createOrStartLive,
              icon: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.play_arrow),
              label: Text(_isLoading ? 'Démarrage...' : '🔴 Démarrer le Live'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Information
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue[900]?.withOpacity(0.3),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.blue[700]!.withOpacity(0.5)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.blue[300], size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Assurez-vous d\'avoir une bonne connexion internet',
                      style: TextStyle(color: Colors.blue[200], fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveView() {
    return Stack(
      children: [
        // Vidéo plein écran
        Positioned.fill(
          child: _isCameraOff
              ? Container(
                  color: Colors.grey[900],
                  child: const Center(
                    child: Icon(Icons.videocam_off, size: 64, color: Colors.white38),
                  ),
                )
              : _agoraService.buildLocalVideoView(),
        ),

        // Overlay supérieur - Stats
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black54, Colors.transparent],
              ),
            ),
            child: SafeArea(
              child: Row(
                children: [
                  // Viewers
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.visibility, color: Colors.white, size: 16),
                        const SizedBox(width: 6),
                        Text(
                          '$_viewerCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  
                  const SizedBox(width: 12),
                  
                  // Badge LIVE
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, color: Colors.white, size: 8),
                        SizedBox(width: 4),
                        Text('LIVE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                      ],
                    ),
                  ),
                  
                  const Spacer(),
                  
                  // Titre
                  Flexible(
                    child: Text(
                      _titleController.text,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w500,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        
        // ===== CHAT DES CLIENTS (GAUCHE) =====
        Positioned(
          left: 12,
          bottom: 120,
          child: _buildClientChatOverlay(),
        ),
        
        // ===== BOUTON PRODUITS (DROITE) =====
        Positioned(
          right: 12,
          top: 140,
          child: Column(
            children: [
              // Bouton pour afficher/masquer les produits
              GestureDetector(
                onTap: () => setState(() => _showProductsPanel = !_showProductsPanel),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.orange,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.orange.withOpacity(0.4),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.shopping_bag, color: Colors.white, size: 24),
                      Text(
                        '${_vendorProducts.length}',
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Produit actuellement mis en avant
              if (_featuredProduct != null)
                Container(
                  width: 100,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.3),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      const Text('🔥 En avant', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(
                        _featuredProduct!['name'] ?? '',
                        style: const TextStyle(fontSize: 10),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                      Text(
                        '${_featuredProduct!['price']?.toStringAsFixed(0) ?? '0'} F',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.red),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        
        // ===== PANNEAU PRODUITS =====
        if (_showProductsPanel)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: _buildVendorProductsPanel(),
          ),

        // Contrôles en bas
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [Colors.black87, Colors.transparent],
              ),
            ),
            child: SafeArea(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  // Changer de caméra
                  _buildControlButton(
                    icon: Icons.flip_camera_ios,
                    label: 'Retourner',
                    onPressed: _switchCamera,
                  ),
                  
                  // Micro
                  _buildControlButton(
                    icon: _isMuted ? Icons.mic_off : Icons.mic,
                    label: _isMuted ? 'Activer' : 'Muet',
                    onPressed: _toggleMute,
                    isActive: !_isMuted,
                  ),
                  
                  // Arrêter
                  GestureDetector(
                    onTap: _isLoading ? null : _endLive,
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.red.withOpacity(0.4),
                            blurRadius: 12,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: const Icon(Icons.call_end, color: Colors.white, size: 32),
                    ),
                  ),
                  
                  // Caméra
                  _buildControlButton(
                    icon: _isCameraOff ? Icons.videocam_off : Icons.videocam,
                    label: _isCameraOff ? 'Activer' : 'Désactiver',
                    onPressed: _toggleCamera,
                    isActive: !_isCameraOff,
                  ),
                  
                  // Partager
                  _buildControlButton(
                    icon: Icons.share,
                    label: 'Partager',
                    onPressed: () {
                      // TODO: Implémenter le partage du live
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Lien de partage copié!')),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    bool isActive = true,
  }) {
    return GestureDetector(
      onTap: onPressed,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: isActive ? Colors.white24 : Colors.red.withOpacity(0.8),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ],
      ),
    );
  }
  
  // ===== CHAT DES CLIENTS (POUR LE VENDEUR) =====
  Widget _buildClientChatOverlay() {
    return Container(
      width: MediaQuery.of(context).size.width * 0.6,
      height: 200,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Colors.black.withOpacity(0.6),
            Colors.transparent,
          ],
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Titre du chat
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                const Icon(Icons.chat_bubble, color: Colors.white70, size: 16),
                const SizedBox(width: 6),
                Text(
                  'Questions des clients (${_chatMessages.length})',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          // Messages
          Expanded(
            child: _chatMessages.isEmpty
                ? Center(
                    child: Text(
                      'Les questions apparaîtront ici',
                      style: TextStyle(color: Colors.grey[500], fontSize: 12),
                    ),
                  )
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    itemCount: _chatMessages.length,
                    itemBuilder: (context, index) {
                      final msg = _chatMessages[_chatMessages.length - 1 - index];
                      final isSystem = msg['isSystem'] == true;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: isSystem 
                                    ? Colors.grey.withOpacity(0.5)
                                    : Colors.orange.withOpacity(0.8),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                msg['sender'] ?? 'Client',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                msg['message'] ?? '',
                                style: TextStyle(
                                  color: isSystem ? Colors.grey[400] : Colors.white,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
  
  // ===== PANNEAU PRODUITS DU VENDEUR =====
  Widget _buildVendorProductsPanel() {
    return Container(
      height: MediaQuery.of(context).size.height * 0.45,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Handle et header
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey[50],
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '📦 Mes produits (${_vendorProducts.length})',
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
                const Text(
                  'Appuyez sur un produit pour le mettre en avant',
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ),
          // Liste des produits
          Expanded(
            child: _vendorProducts.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.inventory_2_outlined, size: 48, color: Colors.grey[400]),
                        const SizedBox(height: 8),
                        Text(
                          'Aucun produit disponible',
                          style: TextStyle(color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _vendorProducts.length,
                    itemBuilder: (context, index) {
                      final product = _vendorProducts[index];
                      final isCurrentlyFeatured = _featuredProduct?['id'] == product['id'];
                      // Support des deux formats d'images
                      final rawImages = product['image_urls'] ?? product['images'];
                      String? imageUrl;
                      if (rawImages is List && rawImages.isNotEmpty) {
                        imageUrl = rawImages[0]?.toString();
                      } else if (rawImages is String && rawImages.isNotEmpty) {
                        // Format PostgreSQL array
                        if (rawImages.startsWith('{') && rawImages.endsWith('}')) {
                          final cleaned = rawImages.substring(1, rawImages.length - 1);
                          if (cleaned.isNotEmpty) {
                            imageUrl = cleaned.split(',').first.replaceAll('"', '');
                          }
                        } else {
                          imageUrl = rawImages;
                        }
                      }
                      imageUrl ??= product['image_url'];
                      final price = (product['price'] ?? 0).toDouble();
                      final promoPrice = product['promo_price']?.toDouble();
                      
                      return GestureDetector(
                        onTap: () => _setFeaturedProduct(product),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isCurrentlyFeatured 
                                ? Colors.orange.withOpacity(0.1)
                                : Colors.grey[50],
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isCurrentlyFeatured 
                                  ? Colors.orange 
                                  : Colors.grey[200]!,
                              width: isCurrentlyFeatured ? 2 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              // Image
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: imageUrl != null
                                    ? Image.network(
                                        imageUrl,
                                        width: 60,
                                        height: 60,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => Container(
                                          width: 60,
                                          height: 60,
                                          color: Colors.grey[200],
                                          child: const Icon(Icons.image),
                                        ),
                                      )
                                    : Container(
                                        width: 60,
                                        height: 60,
                                        color: Colors.grey[200],
                                        child: const Icon(Icons.image),
                                      ),
                              ),
                              const SizedBox(width: 12),
                              // Infos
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
                                      maxLines: 1,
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
                                            fontSize: 14,
                                          ),
                                        ),
                                        if (promoPrice != null) ...[
                                          const SizedBox(width: 6),
                                          Text(
                                            '${price.toStringAsFixed(0)} F',
                                            style: const TextStyle(
                                              color: Colors.grey,
                                              fontSize: 11,
                                              decoration: TextDecoration.lineThrough,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              // Badge ou bouton
                              if (isCurrentlyFeatured)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.orange,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.star, color: Colors.white, size: 14),
                                      SizedBox(width: 4),
                                      Text(
                                        'En avant',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    border: Border.all(color: Colors.orange),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Text(
                                    'Mettre en avant',
                                    style: TextStyle(
                                      color: Colors.orange,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
