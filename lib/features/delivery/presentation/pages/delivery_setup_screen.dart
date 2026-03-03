import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/widgets/auto_location_widget.dart';

class DeliverySetupScreen extends StatefulWidget {
  const DeliverySetupScreen({super.key});

  @override
  State<DeliverySetupScreen> createState() => _DeliverySetupScreenState();
}

class _DeliverySetupScreenState extends State<DeliverySetupScreen> {
  final _supabase = Supabase.instance.client;
  final _formKey = GlobalKey<FormState>();
  final _imagePicker = ImagePicker();
  
  final _fullNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _plateController = TextEditingController();
  final _zoneController = TextEditingController();
  
  String _vehicleType = 'moto';
  bool _isLoading = false;
  bool _isUploadingImage = false;
  int _currentStep = 0;
  
  // Document CNIB
  String? _idCardUrl;
  Uint8List? _idCardBytes;
  String? _idCardFileName;
  
  // Localisation automatique du livreur
  double? _latitude;
  double? _longitude;
  String? _address;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _phoneController.dispose();
    _plateController.dispose();
    _zoneController.dispose();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    final user = _supabase.auth.currentUser;
    if (user != null) {
      _fullNameController.text = user.userMetadata?['full_name'] ?? '';
      _phoneController.text = user.userMetadata?['phone'] ?? '';
    }
  }

  Future<void> _pickIdCard() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      
      if (image == null) return;
      
      setState(() => _isUploadingImage = true);
      
      final bytes = await image.readAsBytes();
      final fileName = 'cnib_${DateTime.now().millisecondsSinceEpoch}.${image.name.split('.').last}';
      
      setState(() {
        _idCardBytes = bytes;
        _idCardFileName = fileName;
      });
      
      // Upload immédiat vers Supabase Storage
      await _uploadIdCard();
      
    } catch (e) {
      debugPrint('Error picking image: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() => _isUploadingImage = false);
    }
  }

  Future<void> _uploadIdCard() async {
    if (_idCardBytes == null || _idCardFileName == null) return;
    
    try {
      final user = _supabase.auth.currentUser!;
      final filePath = 'delivery_documents/${user.id}/$_idCardFileName';
      
      // Upload vers le bucket
      await _supabase.storage.from('documents').uploadBinary(
        filePath,
        _idCardBytes!,
        fileOptions: const FileOptions(
          cacheControl: '3600',
          upsert: true,
        ),
      );
      
      // Obtenir l'URL publique
      final publicUrl = _supabase.storage.from('documents').getPublicUrl(filePath);
      
      setState(() {
        _idCardUrl = publicUrl;
      });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Document téléchargé avec succès'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error uploading ID card: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur upload: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _submitProfile() async {
    if (!_formKey.currentState!.validate()) return;
    
    // Vérifier que la CNIB est uploadée
    if (_idCardUrl == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez télécharger votre pièce d\'identité (CNIB)'),
          backgroundColor: Colors.orange,
        ),
      );
      setState(() => _currentStep = 2); // Retour à l'étape documents
      return;
    }
    
    // Vérifier que la localisation est capturée
    if (_latitude == null || _longitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez patienter pendant la détection de votre position'),
          backgroundColor: Colors.orange,
        ),
      );
      setState(() => _currentStep = 3); // Retour à l'étape confirmation
      return;
    }

    setState(() => _isLoading = true);

    try {
      final user = _supabase.auth.currentUser!;

      // Vérifier si l'utilisateur a déjà un profil livreur
      final existingProfile = await _supabase
          .from('delivery_persons')
          .select('id, status')
          .eq('user_id', user.id)
          .maybeSingle();

      if (existingProfile != null) {
        // Profil existe déjà
        final status = existingProfile['status'];
        if (mounted) {
          if (status == 'pending') {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Votre demande est déjà en cours de vérification'),
                backgroundColor: Colors.orange,
              ),
            );
            context.go('/delivery/pending');
          } else if (status == 'active') {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Vous êtes déjà un livreur actif!'),
                backgroundColor: Colors.green,
              ),
            );
            context.go('/delivery/dashboard');
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Votre profil est $status. Contactez le support.'),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
        return;
      }

      // Créer le profil livreur avec le document CNIB et la localisation
      await _supabase.from('delivery_persons').insert({
        'user_id': user.id,
        'full_name': _fullNameController.text.trim(),
        'phone': _phoneController.text.trim(),
        'vehicle_type': _vehicleType,
        'vehicle_plate': _plateController.text.trim().isNotEmpty 
            ? _plateController.text.trim() 
            : null,
        'primary_zone': _zoneController.text.trim().isNotEmpty 
            ? _zoneController.text.trim() 
            : 'Ouagadougou',
        'id_card_url': _idCardUrl, // URL de la CNIB
        'id_card_verified': false, // En attente de vérification par l'admin
        'status': 'pending', // En attente d'approbation
        'is_available': false,
        // Localisation automatique non modifiable
        'home_latitude': _latitude,
        'home_longitude': _longitude,
        'home_address': _address,
      });

      // Mettre à jour le type d'utilisateur
      await _supabase.from('users').update({
        'user_type': 'delivery',
      }).eq('id', user.id);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Demande envoyée! En attente de vérification.'),
            backgroundColor: Colors.green,
          ),
        );
        context.go('/delivery/pending');
      }
    } catch (e) {
      debugPrint('Error submitting profile: $e');
      // En cas d'erreur, essayer de supprimer tout profil partiellement créé
      try {
        final user = _supabase.auth.currentUser;
        if (user != null) {
          await _supabase
              .from('delivery_persons')
              .delete()
              .eq('user_id', user.id)
              .eq('status', 'pending');
        }
      } catch (_) {
        // Ignorer les erreurs de nettoyage
      }
      
      if (mounted) {
        String errorMessage = 'Erreur lors de l\'inscription';
        if (e.toString().contains('duplicate')) {
          errorMessage = 'Vous avez déjà un profil livreur';
        } else if (e.toString().contains('violates')) {
          errorMessage = 'Données invalides. Vérifiez vos informations.';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Devenir livreur'),
        centerTitle: true,
      ),
      body: Form(
        key: _formKey,
        child: Stepper(
          currentStep: _currentStep,
          onStepContinue: () {
            if (_currentStep < 3) {
              // Validation avant de passer à l'étape suivante
              if (_currentStep == 2 && _idCardUrl == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Veuillez télécharger votre CNIB'),
                    backgroundColor: Colors.orange,
                  ),
                );
                return;
              }
              setState(() => _currentStep++);
            } else {
              _submitProfile();
            }
          },
          onStepCancel: () {
            if (_currentStep > 0) {
              setState(() => _currentStep--);
            }
          },
          controlsBuilder: (context, details) {
            return Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Row(
                children: [
                  ElevatedButton(
                    onPressed: _isLoading || _isUploadingImage ? null : details.onStepContinue,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    ),
                    child: _isLoading && _currentStep == 3
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : Text(_currentStep == 3 ? 'Soumettre ma demande' : 'Continuer'),
                  ),
                  const SizedBox(width: 12),
                  if (_currentStep > 0)
                    TextButton(
                      onPressed: details.onStepCancel,
                      child: const Text('Retour'),
                    ),
                ],
              ),
            );
          },
          steps: [
            // Étape 1: Informations personnelles
            Step(
              title: const Text('Informations'),
              subtitle: const Text('Vos coordonnées'),
              isActive: _currentStep >= 0,
              state: _currentStep > 0 ? StepState.complete : StepState.indexed,
              content: Column(
                children: [
                  TextFormField(
                    controller: _fullNameController,
                    decoration: const InputDecoration(
                      labelText: 'Nom complet',
                      prefixIcon: Icon(Icons.person),
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => v?.isEmpty == true ? 'Requis' : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Téléphone',
                      prefixIcon: Icon(Icons.phone),
                      hintText: 'Ex: +226 70 00 00 00',
                      helperText: 'Avec indicatif pays',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => v?.isEmpty == true ? 'Requis' : null,
                  ),
                ],
              ),
            ),
            
            // Étape 2: Véhicule
            Step(
              title: const Text('Véhicule'),
              subtitle: const Text('Moyen de transport'),
              isActive: _currentStep >= 1,
              state: _currentStep > 1 ? StepState.complete : StepState.indexed,
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Type de véhicule',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      _buildVehicleOption('moto', Icons.two_wheeler, 'Moto'),
                      _buildVehicleOption('velo', Icons.pedal_bike, 'Vélo'),
                      _buildVehicleOption('voiture', Icons.directions_car, 'Voiture'),
                      _buildVehicleOption('pied', Icons.directions_walk, 'À pied'),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_vehicleType == 'moto' || _vehicleType == 'voiture')
                    TextFormField(
                      controller: _plateController,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Plaque d\'immatriculation',
                        prefixIcon: Icon(Icons.confirmation_number),
                        border: OutlineInputBorder(),
                        hintText: 'Ex: BF 1234 AA',
                      ),
                    ),
                ],
              ),
            ),
            
            // Étape 3: Zone de couverture
            Step(
              title: const Text('Documents'),
              subtitle: Text(_idCardUrl != null ? 'CNIB téléchargée ✓' : 'Pièce d\'identité requise'),
              isActive: _currentStep >= 2,
              state: _currentStep > 2 ? StepState.complete : StepState.indexed,
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.amber.shade300),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.badge, color: Colors.amber[700]),
                            const SizedBox(width: 8),
                            const Text(
                              'Pièce d\'identité (CNIB)',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const Spacer(),
                            if (_idCardUrl != null)
                              const Icon(Icons.check_circle, color: Colors.green),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Téléchargez une photo claire de votre Carte Nationale d\'Identité Burkinabè (CNIB). '
                          'Ce document est requis pour vérifier votre identité.',
                          style: TextStyle(fontSize: 13, color: Colors.grey),
                        ),
                        const SizedBox(height: 16),
                        
                        // Aperçu de l'image si uploadée
                        if (_idCardBytes != null) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.memory(
                              _idCardBytes!,
                              height: 150,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              const Icon(Icons.check_circle, color: Colors.green, size: 16),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  _idCardUrl != null 
                                      ? 'Document téléchargé avec succès' 
                                      : 'Document prêt',
                                  style: const TextStyle(color: Colors.green, fontSize: 12),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: _isUploadingImage ? null : _pickIdCard,
                                icon: const Icon(Icons.refresh, size: 16),
                                label: const Text('Changer'),
                              ),
                            ],
                          ),
                        ] else ...[
                          // Bouton pour sélectionner l'image
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _isUploadingImage ? null : _pickIdCard,
                              icon: _isUploadingImage 
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.upload_file),
                              label: Text(_isUploadingImage 
                                  ? 'Téléchargement...' 
                                  : 'Télécharger la CNIB'),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                side: BorderSide(color: Colors.amber.shade700),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline, color: Colors.blue[700], size: 20),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Votre document sera vérifié par notre équipe dans les 24h.',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            
            // Étape 4: Confirmation
            Step(
              title: const Text('Confirmation'),
              subtitle: const Text('Localisation et validation'),
              isActive: _currentStep >= 3,
              state: _currentStep > 3 ? StepState.complete : StepState.indexed,
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Localisation automatique du livreur (non modifiable)
                  AutoLocationWidget(
                    label: 'Votre position actuelle',
                    description: 'Position détectée automatiquement. Cette position sera utilisée comme point de départ pour les livraisons.',
                    mapHeight: 180,
                    showMiniMap: true,
                    markerIcon: Icons.delivery_dining,
                    markerColor: Colors.green,
                    onLocationDetected: (lat, lng, address) {
                      setState(() {
                        _latitude = lat;
                        _longitude = lng;
                        _address = address;
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  
                  TextFormField(
                    controller: _zoneController,
                    decoration: const InputDecoration(
                      labelText: 'Zone principale de livraison',
                      prefixIcon: Icon(Icons.location_on),
                      border: OutlineInputBorder(),
                      hintText: 'Ex: Ouagadougou Centre',
                    ),
                  ),
                  const SizedBox(height: 16),
                  
                  // Récapitulatif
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
                          '📋 Récapitulatif',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(height: 12),
                        _buildRecapRow(Icons.person, 'Nom', _fullNameController.text),
                        _buildRecapRow(Icons.phone, 'Téléphone', _phoneController.text),
                        _buildRecapRow(Icons.two_wheeler, 'Véhicule', _vehicleType),
                        if (_plateController.text.isNotEmpty)
                          _buildRecapRow(Icons.confirmation_number, 'Plaque', _plateController.text),
                        _buildRecapRow(
                          Icons.badge, 
                          'CNIB', 
                          _idCardUrl != null ? '✅ Téléchargée' : '❌ Manquante',
                        ),
                        _buildRecapRow(
                          Icons.gps_fixed, 
                          'Position', 
                          _latitude != null ? '✅ Détectée' : '⏳ En cours...',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.attach_money, color: Colors.green[700]),
                            const SizedBox(width: 8),
                            const Text(
                              'Rémunération',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.green,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          '• 80% des frais de livraison vous reviennent\n'
                          '• Paiement chaque semaine via Mobile Money\n'
                          '• Bonus pour les bonnes évaluations',
                          style: TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.orange.shade200),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.hourglass_empty, color: Colors.orange[700]),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Après soumission, votre demande sera examinée par notre équipe. '
                            'Vous recevrez une notification une fois approuvé.',
                            style: TextStyle(fontSize: 13),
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
    );
  }

  Widget _buildRecapRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: Colors.grey[600]),
          const SizedBox(width: 8),
          Text('$label: ', style: const TextStyle(color: Colors.grey)),
          Expanded(
            child: Text(
              value.isEmpty ? 'Non renseigné' : value,
              style: const TextStyle(fontWeight: FontWeight.w500),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVehicleOption(String type, IconData icon, String label) {
    final isSelected = _vehicleType == type;
    
    return GestureDetector(
      onTap: () => setState(() => _vehicleType = type),
      child: Container(
        width: 80,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? Colors.green : Colors.grey[100],
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? Colors.green : Colors.grey[300]!,
            width: 2,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 28,
              color: isSelected ? Colors.white : Colors.grey[600],
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : Colors.grey[600],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
