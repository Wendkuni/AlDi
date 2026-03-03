import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:io';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/auto_location_widget.dart';
import '../../../../core/utils/error_handler.dart';
import '../../../../core/utils/navigation_helper.dart';

/// Écran de gestion des boutiques du vendeur
class VendorShopsScreen extends StatefulWidget {
  const VendorShopsScreen({super.key});

  @override
  State<VendorShopsScreen> createState() => _VendorShopsScreenState();
}

class _VendorShopsScreenState extends State<VendorShopsScreen> {
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _shops = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadShops();
  }

  Future<void> _loadShops() async {
    setState(() => _isLoading = true);

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return;

      final data = await _supabase
          .from('shops')
          .select('*')
          .eq('vendor_id', userId)
          .order('created_at', ascending: false);

      setState(() {
        _shops = List<Map<String, dynamic>>.from(data);
      });
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteShop(String shopId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer la boutique'),
        content: const Text(
          'Cette action supprimera également tous les produits de cette boutique. Continuer ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _supabase.from('shops').delete().eq('id', shopId);

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Boutique supprimée')));
        _loadShops();
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    }
  }

  void _showShopDialog({Map<String, dynamic>? shop}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ShopFormDialog(shop: shop, onSaved: _loadShops),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes Boutiques'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => NavigationHelper.goBack(context, vendorFallback: '/vendor/dashboard'),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _shops.isEmpty
          ? _buildEmptyState()
          : RefreshIndicator(
              onRefresh: _loadShops,
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _shops.length,
                itemBuilder: (context, index) {
                  return _buildShopCard(_shops[index]);
                },
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showShopDialog(),
        backgroundColor: AppTheme.primaryColor,
        icon: const Icon(Icons.add_business, color: Colors.white),
        label: const Text(
          'Nouvelle boutique',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.store_outlined, size: 100, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            'Aucune boutique',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Créez votre première boutique pour\ncommencer à vendre vos produits',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: Colors.grey.shade500),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => _showShopDialog(),
            icon: const Icon(Icons.add_business),
            label: const Text('Créer ma boutique'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShopCard(Map<String, dynamic> shop) {
    final productCount = shop['products']?[0]?['count'] ?? 0;
    final isVerified = shop['is_verified'] == true;
    final isCertified = shop['is_certified'] == true;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cover image with error handling
          Container(
            height: 120,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
              color: AppTheme.primaryColor.withOpacity(0.1),
            ),
            child:
                shop['cover_url'] != null &&
                    shop['cover_url'].toString().isNotEmpty
                ? ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(16),
                    ),
                    child: Image.network(
                      shop['cover_url'],
                      width: double.infinity,
                      height: 120,
                      fit: BoxFit.cover,
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) return child;
                        return Center(
                          child: CircularProgressIndicator(
                            value: loadingProgress.expectedTotalBytes != null
                                ? loadingProgress.cumulativeBytesLoaded /
                                      loadingProgress.expectedTotalBytes!
                                : null,
                          ),
                        );
                      },
                      errorBuilder: (context, error, stackTrace) {
                        debugPrint('❌ Error loading cover: $error');
                        return Center(
                          child: Icon(
                            Icons.image_not_supported,
                            size: 50,
                            color: AppTheme.primaryColor.withOpacity(0.3),
                          ),
                        );
                      },
                    ),
                  )
                : Center(
                    child: Icon(
                      Icons.storefront,
                      size: 50,
                      color: AppTheme.primaryColor.withOpacity(0.3),
                    ),
                  ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Logo with error handling
                Container(
                  width: 60,
                  height: 60,
                  margin: const EdgeInsets.only(top: -40),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child:
                        shop['logo_url'] != null &&
                            shop['logo_url'].toString().isNotEmpty
                        ? Image.network(
                            shop['logo_url'],
                            width: 60,
                            height: 60,
                            fit: BoxFit.cover,
                            loadingBuilder: (context, child, loadingProgress) {
                              if (loadingProgress == null) return child;
                              return Center(
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              );
                            },
                            errorBuilder: (context, error, stackTrace) {
                              debugPrint('❌ Error loading logo: $error');
                              return Icon(
                                Icons.store,
                                color: AppTheme.primaryColor,
                              );
                            },
                          )
                        : Icon(Icons.store, color: AppTheme.primaryColor),
                  ),
                ),
                const SizedBox(width: 12),

                // Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              shop['name'] ?? 'Ma Boutique',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          // Badge statut boutique
                          if (!isVerified)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.orange.shade50,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.hourglass_empty,
                                    size: 14,
                                    color: Colors.orange.shade700,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'En attente',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Colors.orange.shade700,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else ...[
                            // Badge Actif
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.green.shade50,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.check_circle,
                                    size: 14,
                                    color: Colors.green.shade700,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Actif',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Colors.green.shade700,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // Badge Certifié (si applicable)
                            if (isCertified) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.blue.shade50,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.verified,
                                      size: 14,
                                      color: Colors.blue.shade700,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Certifié',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.blue.shade700,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      if (shop['description'] != null)
                        Text(
                          shop['description'],
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade600,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Stats
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(16),
              ),
            ),
            child: Row(
              children: [
                _buildStatItem(Icons.inventory_2, '$productCount', 'Produits'),
                _buildStatItem(
                  Icons.star,
                  shop['rating']?.toStringAsFixed(1) ?? '0.0',
                  'Note',
                ),
                _buildStatItem(
                  Icons.people,
                  '${shop['follower_count'] ?? 0}',
                  'Abonnés',
                ),
                _buildStatItem(
                  Icons.shopping_bag,
                  '${shop['total_sales'] ?? 0}',
                  'Ventes',
                ),
                const Spacer(),
                PopupMenuButton(
                  icon: const Icon(Icons.more_vert),
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(
                            Icons.edit,
                            size: 20,
                            color: Colors.grey.shade700,
                          ),
                          const SizedBox(width: 8),
                          const Text('Modifier'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'view',
                      child: Row(
                        children: [
                          Icon(
                            Icons.visibility,
                            size: 20,
                            color: Colors.grey.shade700,
                          ),
                          const SizedBox(width: 8),
                          const Text('Voir la boutique'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          const Icon(Icons.delete, size: 20, color: Colors.red),
                          const SizedBox(width: 8),
                          const Text(
                            'Supprimer',
                            style: TextStyle(color: Colors.red),
                          ),
                        ],
                      ),
                    ),
                  ],
                  onSelected: (value) {
                    if (value == 'edit') {
                      _showShopDialog(shop: shop);
                    } else if (value == 'view') {
                      context.push('/shop/${shop['id']}');
                    } else if (value == 'delete') {
                      _deleteShop(shop['id']);
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(IconData icon, String value, String label) {
    return Padding(
      padding: const EdgeInsets.only(right: 16),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: AppTheme.primaryColor),
              const SizedBox(width: 4),
              Text(
                value,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ],
          ),
          Text(
            label,
            style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }
}

/// Dialog pour créer/modifier une boutique
class ShopFormDialog extends StatefulWidget {
  final Map<String, dynamic>? shop;
  final VoidCallback onSaved;

  const ShopFormDialog({super.key, this.shop, required this.onSaved});

  @override
  State<ShopFormDialog> createState() => _ShopFormDialogState();
}

class _ShopFormDialogState extends State<ShopFormDialog> {
  final _supabase = Supabase.instance.client;
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  // Champs de certification (optionnels)
  final _businessRegController = TextEditingController();

  File? _logoImage;
  File? _coverImage;
  File? _cnibFrontImage;
  File? _cnibBackImage;
  String? _existingLogoUrl;
  String? _existingCoverUrl;
  String? _existingCnibFrontUrl;
  String? _existingCnibBackUrl;
  bool _isLoading = false;

  // Localisation GPS
  double? _latitude;
  double? _longitude;

  @override
  void initState() {
    super.initState();
    if (widget.shop != null) {
      _nameController.text = widget.shop!['name'] ?? '';
      _descriptionController.text = widget.shop!['description'] ?? '';
      _phoneController.text = widget.shop!['phone'] ?? '';
      // Ne PAS initialiser l'adresse manuellement - elle sera remplie par la géolocalisation
      // _addressController.text sera mis à jour par AutoLocationWidget via onLocationDetected
      _cityController.text = widget.shop!['city'] ?? '';
      _businessRegController.text =
          widget.shop!['business_registration_number'] ?? '';
      _existingLogoUrl = widget.shop!['logo_url'];
      _existingCoverUrl = widget.shop!['cover_url'];
      _existingCnibFrontUrl = widget.shop!['cnib_front_url'];
      _existingCnibBackUrl = widget.shop!['cnib_back_url'];
      // Récupérer les coordonnées existantes
      _latitude = widget.shop!['latitude'] as double?;
      _longitude = widget.shop!['longitude'] as double?;
    }
  }

  Future<void> _pickImage(String type) async {
    try {
      final bool isSmall =
          type == 'logo' || type == 'cnib_front' || type == 'cnib_back';
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: isSmall ? 512 : 1280,
        maxHeight: isSmall ? 512 : 720,
        imageQuality: 70,
      );

      if (image != null) {
        setState(() {
          switch (type) {
            case 'logo':
              _logoImage = File(image.path);
              break;
            case 'cover':
              _coverImage = File(image.path);
              break;
            case 'cnib_front':
              _cnibFrontImage = File(image.path);
              break;
            case 'cnib_back':
              _cnibBackImage = File(image.path);
              break;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    }
  }

  Future<String?> _uploadImage(File image, String folder) async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) {
        debugPrint('❌ Upload error: User not authenticated');
        return null;
      }

      final bytes = await image.readAsBytes();
      final fileName = '${userId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final filePath = '$folder/$fileName';

      debugPrint('📤 Uploading shop image to: shops/$filePath');
      debugPrint('📤 Image size: ${bytes.length} bytes');

      await _supabase.storage
          .from('shops')
          .uploadBinary(
            filePath,
            bytes,
            fileOptions: const FileOptions(
              upsert: true,
              contentType: 'image/jpeg',
            ),
          );

      final url = _supabase.storage.from('shops').getPublicUrl(filePath);
      debugPrint('✅ Upload success: $url');
      return url;
    } catch (e) {
      debugPrint('❌ Upload error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur upload image: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return null;
    }
  }

  Future<void> _saveShop() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('Non authentifié');

      // Upload images avec feedback
      String? logoUrl = _existingLogoUrl;
      String? coverUrl = _existingCoverUrl;

      if (_logoImage != null) {
        debugPrint('📤 Uploading logo...');
        logoUrl = await _uploadImage(_logoImage!, 'logos');
        if (logoUrl == null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '⚠️ Échec upload logo - La boutique sera créée sans logo',
              ),
              backgroundColor: Colors.orange,
            ),
          );
        }
      }
      if (_coverImage != null) {
        debugPrint('📤 Uploading cover...');
        coverUrl = await _uploadImage(_coverImage!, 'covers');
        if (coverUrl == null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '⚠️ Échec upload bannière - La boutique sera créée sans bannière',
              ),
              backgroundColor: Colors.orange,
            ),
          );
        }
      }

      // Upload des documents de certification (optionnels)
      String? cnibFrontUrl = _existingCnibFrontUrl;
      String? cnibBackUrl = _existingCnibBackUrl;

      if (_cnibFrontImage != null) {
        debugPrint('📤 Uploading CNIB front...');
        cnibFrontUrl = await _uploadImage(_cnibFrontImage!, 'cnib');
      }
      if (_cnibBackImage != null) {
        debugPrint('📤 Uploading CNIB back...');
        cnibBackUrl = await _uploadImage(_cnibBackImage!, 'cnib');
      }

      debugPrint('💾 Saving shop with logo: $logoUrl, cover: $coverUrl');

      final shopData = {
        'vendor_id': userId,
        'name': _nameController.text.trim(),
        'description': _descriptionController.text.trim(),
        'phone': _phoneController.text.trim(),
        'address': _addressController.text.trim(),
        'city': _cityController.text.trim(),
        'logo_url': logoUrl,
        'cover_url': coverUrl,
        // Localisation GPS
        'latitude': _latitude,
        'longitude': _longitude,
        // Champs de certification
        'business_registration_number':
            _businessRegController.text.trim().isNotEmpty
            ? _businessRegController.text.trim()
            : null,
        'cnib_front_url': cnibFrontUrl,
        'cnib_back_url': cnibBackUrl,
      };

      if (widget.shop == null) {
        await _supabase.from('shops').insert(shopData);
      } else {
        await _supabase
            .from('shops')
            .update(shopData)
            .eq('id', widget.shop!['id']);
      }

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.shop == null
                  ? 'Boutique créée avec succès'
                  : 'Boutique modifiée avec succès',
            ),
          ),
        );
        widget.onSaved();
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _businessRegController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.primaryColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
                Expanded(
                  child: Text(
                    widget.shop == null
                        ? 'Nouvelle Boutique'
                        : 'Modifier la Boutique',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
          ),

          // Form
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Cover image
                    const Text(
                      'Image de couverture',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: () => _pickImage('cover'),
                      child: Container(
                        height: 150,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade300),
                          image: _coverImage != null
                              ? DecorationImage(
                                  image: FileImage(_coverImage!),
                                  fit: BoxFit.cover,
                                )
                              : _existingCoverUrl != null
                              ? DecorationImage(
                                  image: NetworkImage(_existingCoverUrl!),
                                  fit: BoxFit.cover,
                                )
                              : null,
                        ),
                        child: _coverImage == null && _existingCoverUrl == null
                            ? Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.add_photo_alternate,
                                    size: 40,
                                    color: Colors.grey.shade400,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Ajouter une bannière',
                                    style: TextStyle(
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Logo
                    const Text(
                      'Logo de la boutique',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () => _pickImage('logo'),
                          child: Container(
                            width: 100,
                            height: 100,
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.grey.shade300),
                              image: _logoImage != null
                                  ? DecorationImage(
                                      image: FileImage(_logoImage!),
                                      fit: BoxFit.cover,
                                    )
                                  : _existingLogoUrl != null
                                  ? DecorationImage(
                                      image: NetworkImage(_existingLogoUrl!),
                                      fit: BoxFit.cover,
                                    )
                                  : null,
                            ),
                            child:
                                _logoImage == null && _existingLogoUrl == null
                                ? Icon(
                                    Icons.add_a_photo,
                                    size: 30,
                                    color: Colors.grey.shade400,
                                  )
                                : null,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            'Le logo sera affiché sur votre boutique et vos produits',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Name
                    TextFormField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'Nom de la boutique *',
                        hintText: 'Ex: Ma Super Boutique',
                        prefixIcon: Icon(Icons.store),
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Le nom est requis';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Description
                    TextFormField(
                      controller: _descriptionController,
                      decoration: const InputDecoration(
                        labelText: 'Description',
                        hintText: 'Décrivez votre boutique...',
                        prefixIcon: Icon(Icons.description),
                        border: OutlineInputBorder(),
                      ),
                      maxLines: 3,
                    ),
                    const SizedBox(height: 16),

                    // Phone
                    TextFormField(
                      controller: _phoneController,
                      decoration: const InputDecoration(
                        labelText: 'Téléphone',
                        hintText: 'Ex: +226 70 00 00 00',
                        helperText: 'Avec indicatif pays',
                        prefixIcon: Icon(Icons.phone),
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 16),

                    // City
                    TextFormField(
                      controller: _cityController,
                      decoration: const InputDecoration(
                        labelText: 'Ville',
                        hintText: 'Ouagadougou',
                        prefixIcon: Icon(Icons.location_city),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Localisation GPS automatique (récupère aussi l'adresse)
                    AutoLocationWidget(
                      label: 'Localisation GPS de la boutique',
                      description:
                          'Position et adresse détectées automatiquement. Les clients pourront vous localiser.',
                      mapHeight: 150,
                      showMiniMap: true,
                      markerIcon: Icons.store,
                      markerColor: AppTheme.primaryColor,
                      initialLatitude: _latitude,
                      initialLongitude: _longitude,
                      onLocationDetected: (lat, lng, address) {
                        setState(() {
                          _latitude = lat;
                          _longitude = lng;
                          // Toujours mettre à jour l'adresse avec celle de la géolocalisation
                          if (address != null && address.isNotEmpty) {
                            _addressController.text = address;
                          }
                        });
                      },
                    ),

                    // Affichage de l'adresse détectée (lecture seule)
                    if (_addressController.text.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.green.shade200),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.location_on,
                              color: Colors.green.shade700,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _addressController.text,
                                style: TextStyle(
                                  color: Colors.green.shade800,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 32),

                    // ==========================================
                    // SECTION CERTIFICATION (Optionnelle)
                    // ==========================================
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.blue.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.verified, color: Colors.blue.shade700),
                              const SizedBox(width: 8),
                              Text(
                                'Certification Vendeur',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: Colors.blue.shade700,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.green.shade100,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Badge Certifié',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.green.shade700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Remplissez ces informations pour obtenir le badge "Certifié" sur votre boutique et vos produits.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.blue.shade600,
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Registre de commerce
                          Text(
                            'pas obligatoire',
                            style: TextStyle(
                              fontSize: 11,
                              fontStyle: FontStyle.italic,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          TextFormField(
                            controller: _businessRegController,
                            decoration: const InputDecoration(
                              labelText: 'Numéro Registre de Commerce (RCCM)',
                              hintText: 'BF-OUA-01-XXXXX',
                              prefixIcon: Icon(Icons.business),
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // CNIB Recto
                          Text(
                            'pas obligatoire',
                            style: TextStyle(
                              fontSize: 11,
                              fontStyle: FontStyle.italic,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'CNIB - Recto',
                            style: TextStyle(fontWeight: FontWeight.w500),
                          ),
                          const SizedBox(height: 8),
                          GestureDetector(
                            onTap: () => _pickImage('cnib_front'),
                            child: Container(
                              height: 120,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.grey.shade300),
                                image: _cnibFrontImage != null
                                    ? DecorationImage(
                                        image: FileImage(_cnibFrontImage!),
                                        fit: BoxFit.cover,
                                      )
                                    : _existingCnibFrontUrl != null
                                    ? DecorationImage(
                                        image: NetworkImage(
                                          _existingCnibFrontUrl!,
                                        ),
                                        fit: BoxFit.cover,
                                      )
                                    : null,
                              ),
                              child:
                                  _cnibFrontImage == null &&
                                      _existingCnibFrontUrl == null
                                  ? Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.credit_card,
                                          size: 32,
                                          color: Colors.grey.shade400,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Ajouter CNIB recto',
                                          style: TextStyle(
                                            color: Colors.grey.shade600,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    )
                                  : null,
                            ),
                          ),
                          const SizedBox(height: 16),

                          // CNIB Verso
                          Text(
                            'pas obligatoire',
                            style: TextStyle(
                              fontSize: 11,
                              fontStyle: FontStyle.italic,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'CNIB - Verso',
                            style: TextStyle(fontWeight: FontWeight.w500),
                          ),
                          const SizedBox(height: 8),
                          GestureDetector(
                            onTap: () => _pickImage('cnib_back'),
                            child: Container(
                              height: 120,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.grey.shade300),
                                image: _cnibBackImage != null
                                    ? DecorationImage(
                                        image: FileImage(_cnibBackImage!),
                                        fit: BoxFit.cover,
                                      )
                                    : _existingCnibBackUrl != null
                                    ? DecorationImage(
                                        image: NetworkImage(
                                          _existingCnibBackUrl!,
                                        ),
                                        fit: BoxFit.cover,
                                      )
                                    : null,
                              ),
                              child:
                                  _cnibBackImage == null &&
                                      _existingCnibBackUrl == null
                                  ? Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.credit_card,
                                          size: 32,
                                          color: Colors.grey.shade400,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Ajouter CNIB verso',
                                          style: TextStyle(
                                            color: Colors.grey.shade600,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    )
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ),

          // Save button
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 10,
                  offset: const Offset(0, -5),
                ),
              ],
            ),
            child: SafeArea(
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _saveShop,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          widget.shop == null
                              ? 'Créer la boutique'
                              : 'Enregistrer',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
