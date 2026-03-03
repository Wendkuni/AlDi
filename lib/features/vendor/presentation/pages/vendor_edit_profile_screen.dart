import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/theme/app_theme.dart';

/// Page d'édition du profil vendeur
class VendorEditProfileScreen extends StatefulWidget {
  final Map<String, dynamic> userData;
  final Map<String, dynamic>? vendorData;

  const VendorEditProfileScreen({
    super.key,
    required this.userData,
    this.vendorData,
  });

  @override
  State<VendorEditProfileScreen> createState() => _VendorEditProfileScreenState();
}

class _VendorEditProfileScreenState extends State<VendorEditProfileScreen> {
  final _supabase = Supabase.instance.client;
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _fullNameController;
  late TextEditingController _phoneController;
  late TextEditingController _emailController;
  late TextEditingController _shopNameController;
  late TextEditingController _addressController;
  late TextEditingController _descriptionController;
  
  String? _selectedCity;
  bool _isLoading = false;

  // Liste des villes du Burkina Faso
  static const List<String> _cities = [
    'Ouagadougou',
    'Bobo-Dioulasso',
    'Koudougou',
    'Banfora',
    'Ouahigouya',
    'Pouytenga',
    'Kaya',
    'Tenkodogo',
    'Fada N\'Gourma',
    'Dédougou',
    'Houndé',
    'Ziniaré',
    'Manga',
    'Djibo',
    'Gaoua',
    'Réo',
    'Léo',
    'Kongoussi',
    'Nouna',
    'Yako',
    'Boulsa',
    'Dori',
    'Pô',
    'Diapaga',
    'Tougan',
    'Bogandé',
    'Zorgo',
    'Koupéla',
    'Solenzo',
    'Kombissiri',
    'Autre',
  ];

  @override
  void initState() {
    super.initState();
    _fullNameController = TextEditingController(text: widget.userData['full_name'] ?? '');
    _phoneController = TextEditingController(text: widget.userData['phone'] ?? '');
    _emailController = TextEditingController(text: widget.userData['email'] ?? '');
    _shopNameController = TextEditingController(text: widget.vendorData?['shop_name'] ?? '');
    _addressController = TextEditingController(text: widget.vendorData?['address'] ?? '');
    _descriptionController = TextEditingController(text: widget.vendorData?['description'] ?? '');
    _selectedCity = widget.userData['city'];
    
    if (_selectedCity != null && !_cities.contains(_selectedCity)) {
      _selectedCity = 'Autre';
    }
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _shopNameController.dispose();
    _addressController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('Utilisateur non connecté');

      // Mettre à jour la table users
      await _supabase.from('users').update({
        'full_name': _fullNameController.text.trim(),
        'phone': _phoneController.text.trim(),
        'city': _selectedCity,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', userId);

      // Mettre à jour la table vendors si elle existe
      if (widget.vendorData != null) {
        await _supabase.from('vendors').update({
          'shop_name': _shopNameController.text.trim(),
          'phone': _phoneController.text.trim(),
          'address': _addressController.text.trim(),
          'description': _descriptionController.text.trim().isNotEmpty 
              ? _descriptionController.text.trim() 
              : null,
          'updated_at': DateTime.now().toIso8601String(),
        }).eq('id', userId);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profil mis à jour avec succès'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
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
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Modifier le profil'),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Header gradient
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppTheme.primaryColor, AppTheme.secondaryColor],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Column(
                children: [
                  // Avatar
                  Stack(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: CircleAvatar(
                          radius: 50,
                          backgroundColor: Colors.grey[200],
                          child: Text(
                            (_fullNameController.text.isNotEmpty 
                                ? _fullNameController.text[0] 
                                : 'V').toUpperCase(),
                            style: TextStyle(
                              fontSize: 40,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.2),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.camera_alt,
                            size: 20,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            
            // Formulaire
            Padding(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Section Informations personnelles
                    _buildSectionTitle('Informations personnelles', Icons.person),
                    const SizedBox(height: 16),
                    
                    // Nom complet
                    TextFormField(
                      controller: _fullNameController,
                      decoration: _buildInputDecoration(
                        'Nom complet *',
                        Icons.person_outline,
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Le nom est requis';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    
                    // Téléphone
                    TextFormField(
                      controller: _phoneController,
                      decoration: _buildInputDecoration(
                        'Téléphone *',
                        Icons.phone,
                        hint: 'Ex: +226 70 00 00 00',
                      ),
                      keyboardType: TextInputType.phone,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Le téléphone est requis';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    
                    // Email (lecture seule)
                    TextFormField(
                      controller: _emailController,
                      decoration: _buildInputDecoration(
                        'Email',
                        Icons.email,
                      ).copyWith(
                        filled: true,
                        fillColor: Colors.grey[100],
                      ),
                      readOnly: true,
                    ),
                    const SizedBox(height: 16),
                    
                    // Ville
                    DropdownButtonFormField<String>(
                      value: _selectedCity,
                      decoration: _buildInputDecoration(
                        'Ville *',
                        Icons.location_city,
                      ),
                      items: _cities.map((city) {
                        return DropdownMenuItem(
                          value: city,
                          child: Text(city),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() => _selectedCity = value);
                      },
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Veuillez sélectionner une ville';
                        }
                        return null;
                      },
                    ),
                    
                    const SizedBox(height: 32),
                    
                    // Section Informations boutique
                    if (widget.vendorData != null) ...[
                      _buildSectionTitle('Informations boutique', Icons.store),
                      const SizedBox(height: 16),
                      
                      // Nom de la boutique
                      TextFormField(
                        controller: _shopNameController,
                        decoration: _buildInputDecoration(
                          'Nom de la boutique',
                          Icons.storefront,
                        ),
                      ),
                      const SizedBox(height: 16),
                      
                      // Adresse
                      TextFormField(
                        controller: _addressController,
                        decoration: _buildInputDecoration(
                          'Adresse',
                          Icons.location_on,
                        ),
                        maxLines: 2,
                      ),
                      const SizedBox(height: 16),
                      
                      // Description
                      TextFormField(
                        controller: _descriptionController,
                        decoration: _buildInputDecoration(
                          'Description de la boutique',
                          Icons.description,
                          hint: 'Décrivez votre activité...',
                        ),
                        maxLines: 4,
                      ),
                      const SizedBox(height: 32),
                    ],
                    
                    // Bouton Enregistrer
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _saveProfile,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _isLoading
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'Enregistrer les modifications',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppTheme.primaryColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            color: AppTheme.primaryColor,
            size: 20,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  InputDecoration _buildInputDecoration(String label, IconData icon, {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, color: AppTheme.primaryColor),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppTheme.primaryColor, width: 2),
      ),
    );
  }
}
