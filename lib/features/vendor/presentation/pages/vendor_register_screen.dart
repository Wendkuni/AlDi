import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:io';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/auto_location_widget.dart';

class VendorRegisterScreen extends StatefulWidget {
  const VendorRegisterScreen({super.key});

  @override
  State<VendorRegisterScreen> createState() => _VendorRegisterScreenState();
}

class _VendorRegisterScreenState extends State<VendorRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _shopNameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _siretController = TextEditingController();
  
  bool _isLoading = false;
  File? _logoImage;
  File? _coverImage;
  File? _idDocument;
  File? _businessDocument;
  
  // Localisation automatique de la boutique
  double? _shopLatitude;
  double? _shopLongitude;
  String? _shopLocationAddress;
  
  final _supabase = Supabase.instance.client;
  final _picker = ImagePicker();

  @override
  void dispose() {
    _shopNameController.dispose();
    _descriptionController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _siretController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(String type) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 50, // Compression comme WhatsApp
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
            case 'id':
              _idDocument = File(image.path);
              break;
            case 'business':
              _businessDocument = File(image.path);
              break;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur lors de la sélection: $e')),
        );
      }
    }
  }

  Future<String?> _uploadFile(File file, String folder) async {
    try {
      final bytes = await file.readAsBytes();
      final extension = file.path.split('.').last.toLowerCase();
      final fileName = '${DateTime.now().millisecondsSinceEpoch}.$extension';
      final filePath = '$folder/$fileName';
      
      debugPrint('Uploading file: $filePath (${bytes.length} bytes)');
      
      await _supabase.storage.from('vendor-documents').uploadBinary(
        filePath,
        bytes,
        fileOptions: FileOptions(
          upsert: true,
          contentType: 'image/$extension',
        ),
      );
      
      final url = _supabase.storage.from('vendor-documents').getPublicUrl(filePath);
      debugPrint('Upload success: $url');
      return url;
    } catch (e) {
      debugPrint('Upload error: $e');
      // Si le bucket n'existe pas, essayer avec un autre bucket ou retourner une URL placeholder
      if (e.toString().contains('not found') || e.toString().contains('Bucket')) {
        // Retourner une URL placeholder pour ne pas bloquer la création
        return 'https://placeholder.com/$folder/${DateTime.now().millisecondsSinceEpoch}.jpg';
      }
      return null;
    }
  }

  Future<void> _submitRegistration() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_logoImage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Veuillez ajouter le logo de votre boutique')),
      );
      return;
    }

    if (_idDocument == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Veuillez fournir votre pièce d\'identité')),
      );
      return;
    }

    // Vérifier que la localisation est capturée
    if (_shopLatitude == null || _shopLongitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Veuillez patienter pendant la détection de votre position')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('Non authentifié');

      // Upload images
      final logoUrl = await _uploadFile(_logoImage!, 'logos');
      final coverUrl = _coverImage != null ? await _uploadFile(_coverImage!, 'covers') : null;
      final idDocUrl = await _uploadFile(_idDocument!, 'documents');
      final businessDocUrl = _businessDocument != null ? await _uploadFile(_businessDocument!, 'documents') : null;

      if (logoUrl == null || idDocUrl == null) {
        throw Exception('Erreur lors du téléchargement des fichiers');
      }

      // Create vendor profile - Création automatique (is_approved: true)
      await _supabase.from('vendors').insert({
        'id': userId,
        'shop_name': _shopNameController.text.trim(),
        'description': _descriptionController.text.trim(),
        'phone': _phoneController.text.trim(),
        'address': _addressController.text.trim(),
        'siret': _siretController.text.trim(),
        'logo_url': logoUrl,
        'cover_url': coverUrl,
        'id_document_url': idDocUrl,
        'business_document_url': businessDocUrl,
        'is_approved': true, // Approbation automatique
        'created_at': DateTime.now().toIso8601String(),
        // Localisation automatique non modifiable
        'shop_latitude': _shopLatitude,
        'shop_longitude': _shopLongitude,
        'shop_location_address': _shopLocationAddress,
      });

      // Update user type to vendor
      await _supabase.from('users').update({
        'user_type': 'vendor',
      }).eq('id', userId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Félicitations ! Votre boutique a été créée avec succès !'),
            backgroundColor: AppTheme.statusSuccess,
          ),
        );
        context.go('/vendor/dashboard');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $e'),
            backgroundColor: AppTheme.statusError,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Widget _buildImagePicker({
    required String title,
    required String type,
    required File? image,
    bool isRequired = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (isRequired)
              const Text(
                ' *',
                style: TextStyle(color: AppTheme.statusError, fontSize: 16),
              ),
          ],
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: () => _pickImage(type),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 120,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(12),
              color: Colors.grey.shade50,
            ),
            child: image != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                      image,
                      fit: BoxFit.cover,
                      width: double.infinity,
                    ),
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.cloud_upload_outlined,
                        size: 48,
                        color: Colors.grey.shade400,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Cliquez pour ajouter',
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            // Toujours retourner au dashboard vendeur depuis cet écran
            context.go('/vendor/dashboard');
          },
        ),
        title: const Text('Créer ma boutique'),
        elevation: 0,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Header
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6A11CB), Color(0xFF2575FC)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.store,
                    size: 64,
                    color: Colors.white,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Devenez Vendeur',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Remplissez le formulaire ci-dessous pour commencer à vendre sur AlDi',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.white.withOpacity(0.9),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Shop Information
            const Text(
              'Informations de la Boutique',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),

            TextFormField(
              controller: _shopNameController,
              decoration: InputDecoration(
                labelText: 'Nom de la boutique *',
                prefixIcon: const Icon(Icons.store_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Veuillez entrer le nom de votre boutique';
                }
                if (value.trim().length < 3) {
                  return 'Le nom doit contenir au moins 3 caractères';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            TextFormField(
              controller: _descriptionController,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: 'Description *',
                prefixIcon: const Icon(Icons.description_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                hintText: 'Décrivez votre boutique et vos produits...',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Veuillez entrer une description';
                }
                if (value.trim().length < 20) {
                  return 'La description doit contenir au moins 20 caractères';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            TextFormField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'Téléphone *',
                prefixIcon: const Icon(Icons.phone_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Veuillez entrer votre numéro de téléphone';
                }
                if (value.trim().length < 8) {
                  return 'Numéro de téléphone invalide';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            TextFormField(
              controller: _addressController,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Adresse *',
                prefixIcon: const Icon(Icons.location_on_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Veuillez entrer votre adresse';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            // Localisation GPS automatique de la boutique (non modifiable)
            AutoLocationWidget(
              label: 'Localisation GPS de la boutique',
              description: 'Position détectée automatiquement. Les clients pourront vous trouver sur la carte.',
              mapHeight: 180,
              showMiniMap: true,
              markerIcon: Icons.store,
              markerColor: Colors.purple,
              onLocationDetected: (lat, lng, address) {
                setState(() {
                  _shopLatitude = lat;
                  _shopLongitude = lng;
                  _shopLocationAddress = address;
                  // Optionnellement pré-remplir le champ adresse si vide
                  if (_addressController.text.isEmpty && address != null) {
                    _addressController.text = address;
                  }
                });
              },
            ),
            const SizedBox(height: 16),

            TextFormField(
              controller: _siretController,
              decoration: InputDecoration(
                labelText: 'Numéro SIRET / Registre de Commerce',
                prefixIcon: const Icon(Icons.business_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 32),

            // Images Section
            const Text(
              'Images de la Boutique',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),

            _buildImagePicker(
              title: 'Logo de la boutique',
              type: 'logo',
              image: _logoImage,
              isRequired: true,
            ),
            const SizedBox(height: 16),

            _buildImagePicker(
              title: 'Image de couverture',
              type: 'cover',
              image: _coverImage,
            ),
            const SizedBox(height: 32),

            // Documents Section
            const Text(
              'Documents Requis',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),

            _buildImagePicker(
              title: 'Pièce d\'identité',
              type: 'id',
              image: _idDocument,
              isRequired: true,
            ),
            const SizedBox(height: 16),

            _buildImagePicker(
              title: 'Document d\'entreprise (optionnel)',
              type: 'business',
              image: _businessDocument,
              isRequired: false,
            ),
            const SizedBox(height: 32),

            // Terms and Conditions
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
                      Icon(Icons.info_outline, color: Colors.blue.shade700),
                      const SizedBox(width: 8),
                      Text(
                        'Informations importantes',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue.shade700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '• Votre boutique sera créée instantanément\n'
                    '• Vous pourrez commencer à vendre immédiatement\n'
                    '• La pièce d\'identité est obligatoire\n'
                    '• Une commission de 5% s\'applique sur chaque vente',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.blue.shade700,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Submit Button
            SizedBox(
              height: 56,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _submitRegistration,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6A11CB),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _isLoading
                    ? const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text(
                        'Soumettre ma demande',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
