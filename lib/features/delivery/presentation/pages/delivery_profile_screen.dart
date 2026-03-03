import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/services/push_notification_service.dart';

class DeliveryProfileScreen extends StatefulWidget {
  final bool showBottomNav;
  
  const DeliveryProfileScreen({super.key, this.showBottomNav = true});

  @override
  State<DeliveryProfileScreen> createState() => _DeliveryProfileScreenState();
}

class _DeliveryProfileScreenState extends State<DeliveryProfileScreen> {
  final _supabase = Supabase.instance.client;
  final _formKey = GlobalKey<FormState>();
  
  bool _isLoading = true;
  bool _isSaving = false;
  Map<String, dynamic>? _profile;
  Map<String, dynamic>? _user;
  
  final _fullNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _plateController = TextEditingController();
  final _zoneController = TextEditingController();
  String _vehicleType = 'moto';

  @override
  void initState() {
    super.initState();
    _checkStatusAndLoad();
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _phoneController.dispose();
    _plateController.dispose();
    _zoneController.dispose();
    super.dispose();
  }

  Future<void> _checkStatusAndLoad() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        if (mounted) context.go('/login');
        return;
      }

      final profile = await _supabase
          .from('delivery_persons')
          .select('status')
          .eq('user_id', user.id)
          .maybeSingle();

      if (profile == null || profile['status'] != 'active') {
        if (mounted) context.go('/delivery/pending');
        return;
      }

      _loadProfile();
    } catch (e) {
      if (mounted) context.go('/delivery/pending');
    }
  }

  Future<void> _loadProfile() async {
    setState(() => _isLoading = true);
    
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      // Charger les infos utilisateur
      final userData = await _supabase
          .from('users')
          .select()
          .eq('id', user.id)
          .single();
      
      _user = userData;

      // Charger le profil livreur
      final profile = await _supabase
          .from('delivery_persons')
          .select()
          .eq('user_id', user.id)
          .single();
      
      _profile = profile;
      
      // Pré-remplir les champs
      _fullNameController.text = profile['full_name'] ?? '';
      _phoneController.text = profile['phone'] ?? '';
      _plateController.text = profile['vehicle_plate'] ?? '';
      _zoneController.text = profile['primary_zone'] ?? '';
      _vehicleType = profile['vehicle_type'] ?? 'moto';

    } catch (e) {
      debugPrint('Erreur chargement profil: $e');
    }
    
    setState(() => _isLoading = false);
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;
    
    setState(() => _isSaving = true);
    
    try {
      await _supabase
          .from('delivery_persons')
          .update({
            'full_name': _fullNameController.text.trim(),
            'phone': _phoneController.text.trim(),
            'vehicle_type': _vehicleType,
            'vehicle_plate': _plateController.text.trim().isNotEmpty 
                ? _plateController.text.trim() 
                : null,
            'primary_zone': _zoneController.text.trim().isNotEmpty 
                ? _zoneController.text.trim() 
                : 'Ouagadougou',
          })
          .eq('id', _profile!['id']);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profil mis à jour!'),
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
    }
    
    setState(() => _isSaving = false);
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Déconnexion'),
        content: const Text('Voulez-vous vraiment vous déconnecter?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Déconnexion'),
          ),
        ],
      ),
    );
    
    if (confirm == true) {
      // Arrêter les vérifications actives mais garder les notifications
      PushNotificationService().stopActiveChecks();
      await _supabase.auth.signOut();
      if (mounted) {
        context.go('/home');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mon Profil'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.red),
            onPressed: _logout,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Avatar et stats
              _buildProfileHeader(),
              
              const SizedBox(height: 24),
              
              // Informations personnelles
              const Text(
                'Informations personnelles',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              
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
                decoration: const InputDecoration(
                  labelText: 'Téléphone',
                  prefixIcon: Icon(Icons.phone),
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.phone,
                validator: (v) => v?.isEmpty == true ? 'Requis' : null,
              ),
              
              const SizedBox(height: 24),
              
              // Véhicule
              const Text(
                'Véhicule',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              
              DropdownButtonFormField<String>(
                value: _vehicleType,
                decoration: const InputDecoration(
                  labelText: 'Type de véhicule',
                  prefixIcon: Icon(Icons.two_wheeler),
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'moto', child: Text('Moto')),
                  DropdownMenuItem(value: 'velo', child: Text('Vélo')),
                  DropdownMenuItem(value: 'voiture', child: Text('Voiture')),
                  DropdownMenuItem(value: 'pied', child: Text('À pied')),
                ],
                onChanged: (v) => setState(() => _vehicleType = v!),
              ),
              
              const SizedBox(height: 16),
              
              TextFormField(
                controller: _plateController,
                decoration: const InputDecoration(
                  labelText: 'Plaque d\'immatriculation (optionnel)',
                  prefixIcon: Icon(Icons.confirmation_number),
                  border: OutlineInputBorder(),
                ),
              ),
              
              const SizedBox(height: 24),
              
              // Zone
              const Text(
                'Zone de livraison',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              
              TextFormField(
                controller: _zoneController,
                decoration: const InputDecoration(
                  labelText: 'Zone principale',
                  prefixIcon: Icon(Icons.location_on),
                  border: OutlineInputBorder(),
                  hintText: 'Ex: Ouagadougou, Bobo-Dioulasso',
                ),
              ),
              
              const SizedBox(height: 32),
              
              // Bouton sauvegarder
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _saveProfile,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Enregistrer'),
                ),
              ),
              
              const SizedBox(height: 24),
              
              // Statut du compte
              _buildAccountStatus(),
              
              const SizedBox(height: 32),
              
              // Bouton de déconnexion
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _logout,
                  icon: const Icon(Icons.logout, color: Colors.red),
                  label: const Text(
                    'Se déconnecter',
                    style: TextStyle(color: Colors.red),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    side: const BorderSide(color: Colors.red),
                  ),
                ),
              ),
              
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileHeader() {
    final rating = _profile?['rating'] ?? 0.0;
    final totalDeliveries = _profile?['total_deliveries'] ?? 0;
    
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 40,
              backgroundColor: Colors.green[100],
              child: Icon(
                Icons.delivery_dining,
                size: 40,
                color: Colors.green[700],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _fullNameController.text,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.star, size: 16, color: Colors.amber[700]),
                      const SizedBox(width: 4),
                      Text(
                        rating.toStringAsFixed(1),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 16),
                      Icon(Icons.local_shipping, size: 16, color: Colors.grey[600]),
                      const SizedBox(width: 4),
                      Text('$totalDeliveries livraisons'),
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

  Widget _buildAccountStatus() {
    final status = _profile?['status'] ?? 'unknown';
    final isActive = status == 'active';
    
    return Card(
      color: isActive ? Colors.green[50] : Colors.orange[50],
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              isActive ? Icons.verified : Icons.pending,
              color: isActive ? Colors.green : Colors.orange,
              size: 32,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isActive ? 'Compte actif' : 'En attente de vérification',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isActive ? Colors.green[700] : Colors.orange[700],
                    ),
                  ),
                  Text(
                    isActive 
                        ? 'Vous pouvez recevoir des livraisons'
                        : 'Votre profil est en cours de vérification',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[600],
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
}
