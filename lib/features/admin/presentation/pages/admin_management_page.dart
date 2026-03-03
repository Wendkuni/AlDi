import 'package:flutter/material.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../core/services/admin_log_service.dart';
import '../../../auth/domain/admin_model.dart';

class AdminManagementPage extends StatefulWidget {
  final bool embedded;
  
  const AdminManagementPage({super.key, this.embedded = false});

  @override
  State<AdminManagementPage> createState() => _AdminManagementPageState();
}

class _AdminManagementPageState extends State<AdminManagementPage> {
  List<AdminModel> _admins = [];
  AdminModel? _currentAdmin;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAdmins();
  }

  Future<void> _loadAdmins() async {
    setState(() => _isLoading = true);

    try {
      final supabase = SupabaseService.client;
      final user = supabase.auth.currentUser;

      // Charger l'admin actuel
      final currentAdminResponse = await supabase
          .from('admins')
          .select()
          .eq('id', user!.id)
          .single();
      _currentAdmin = AdminModel.fromJson(currentAdminResponse);

      // Charger tous les admins
      final adminsResponse = await supabase
          .from('admins')
          .select()
          .order('created_at', ascending: false);

      _admins = (adminsResponse as List)
          .map((json) => AdminModel.fromJson(json))
          .toList();

      setState(() => _isLoading = false);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: ${e.toString()}')),
        );
      }
      setState(() => _isLoading = false);
    }
  }

  Future<void> _showCreateAdminDialog() async {
    if (!(_currentAdmin?.canCreateAdmins ?? false)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vous n\'avez pas la permission de créer des administrateurs'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final formKey = GlobalKey<FormState>();
    final emailController = TextEditingController();
    final nameController = TextEditingController();
    final passwordController = TextEditingController();
    String selectedRole = 'admin';

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Créer un nouvel administrateur'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: emailController,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    prefixIcon: Icon(Icons.email),
                  ),
                  validator: (value) {
                    if (value == null || !value.contains('@')) {
                      return 'Email invalide';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Nom complet',
                    prefixIcon: Icon(Icons.person),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Nom requis';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Mot de passe',
                    prefixIcon: Icon(Icons.lock),
                  ),
                  validator: (value) {
                    if (value == null || value.length < 8) {
                      return 'Le mot de passe doit contenir au moins 8 caractères';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  value: selectedRole,
                  decoration: const InputDecoration(
                    labelText: 'Rôle',
                    prefixIcon: Icon(Icons.admin_panel_settings),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'super_admin', child: Text('Super Admin')),
                    DropdownMenuItem(value: 'admin', child: Text('Admin')),
                    DropdownMenuItem(value: 'moderator', child: Text('Modérateur')),
                  ],
                  onChanged: (value) {
                    selectedRole = value!;
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (formKey.currentState!.validate()) {
                Navigator.pop(context);
                await _createAdmin(
                  email: emailController.text,
                  fullName: nameController.text,
                  password: passwordController.text,
                  role: selectedRole,
                );
              }
            },
            child: const Text('Créer'),
          ),
        ],
      ),
    );
  }

  Future<void> _createAdmin({
    required String email,
    required String fullName,
    required String password,
    required String role,
  }) async {
    try {
      final supabase = SupabaseService.client;

      // Créer l'utilisateur dans Supabase Auth
      final authResponse = await supabase.auth.signUp(
        email: email,
        password: password,
      );

      if (authResponse.user == null) {
        throw Exception('Échec de la création du compte');
      }

      // Créer l'entrée admin
      await supabase.from('admins').insert({
        'id': authResponse.user!.id,
        'email': email,
        'full_name': fullName,
        'role': role,
        'created_by': _currentAdmin!.id,
      });

      // Logger l'action
      await AdminLogService.logCreate(
        adminId: _currentAdmin!.id,
        targetType: 'admin',
        targetId: authResponse.user!.id,
        category: AdminLogService.categoryAdmins,
        data: {
          'email': email,
          'full_name': fullName,
          'role': role,
        },
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Administrateur créé avec succès'),
            backgroundColor: Colors.green,
          ),
        );
        _loadAdmins();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _toggleAdminStatus(AdminModel admin) async {
    try {
      final supabase = SupabaseService.client;

      await supabase.from('admins').update({
        'is_active': !admin.isActive,
      }).eq('id', admin.id);

      // Logger l'action
      await AdminLogService.logUpdate(
        adminId: _currentAdmin!.id,
        targetType: 'admin',
        targetId: admin.id,
        category: AdminLogService.categoryAdmins,
        oldData: {'is_active': admin.isActive},
        newData: {'is_active': !admin.isActive},
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Admin ${!admin.isActive ? "activé" : "désactivé"} avec succès',
            ),
            backgroundColor: Colors.green,
          ),
        );
        _loadAdmins();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _deleteAdmin(AdminModel admin) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmer la suppression'),
        content: Text(
          'Êtes-vous sûr de vouloir supprimer l\'administrateur "${admin.fullName}" ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final supabase = SupabaseService.client;

      await supabase.from('admins').delete().eq('id', admin.id);

      // Logger l'action
      await AdminLogService.logDelete(
        adminId: _currentAdmin!.id,
        targetType: 'admin',
        targetId: admin.id,
        category: AdminLogService.categoryAdmins,
        data: {
          'email': admin.email,
          'full_name': admin.fullName,
          'role': admin.role,
        },
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Administrateur supprimé avec succès'),
            backgroundColor: Colors.green,
          ),
        );
        _loadAdmins();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Color _getRoleColor(String role) {
    switch (role) {
      case 'super_admin':
        return Colors.red;
      case 'admin':
        return Colors.blue;
      case 'moderator':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  String _getRoleLabel(String role) {
    switch (role) {
      case 'super_admin':
        return 'Super Admin';
      case 'admin':
        return 'Admin';
      case 'moderator':
        return 'Modérateur';
      default:
        return role;
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = _isLoading
        ? const Center(child: CircularProgressIndicator())
        : _admins.isEmpty
            ? const Center(
                child: Text('Aucun administrateur trouvé'),
              )
            : ListView.builder(
                padding: const EdgeInsets.all(16.0),
                itemCount: _admins.length,
                itemBuilder: (context, index) {
                  final admin = _admins[index];
                  final isCurrentUser = admin.id == _currentAdmin?.id;

                  return Card(
                    margin: const EdgeInsets.only(bottom: 16.0),
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(16.0),
                      leading: CircleAvatar(
                        radius: 30,
                        backgroundColor: _getRoleColor(admin.role),
                        child: Text(
                          admin.fullName.substring(0, 1).toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      title: Row(
                        children: [
                          Text(
                            admin.fullName,
                            style: TextStyle(
                              fontWeight: isCurrentUser
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                          if (isCurrentUser) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .primary
                                      .withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  'VOUS',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Theme.of(context).colorScheme.primary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Text(admin.email),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _getRoleColor(admin.role).withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    _getRoleLabel(admin.role),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: _getRoleColor(admin.role),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: admin.isActive
                                        ? Colors.green.withOpacity(0.1)
                                        : Colors.red.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    admin.isActive ? 'Actif' : 'Inactif',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color:
                                          admin.isActive ? Colors.green : Colors.red,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (admin.lastLoginAt != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Dernière connexion: ${_formatDate(admin.lastLoginAt!)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey[600],
                                ),
                              ),
                            ],
                          ],
                        ),
                        trailing: !isCurrentUser &&
                                (_currentAdmin?.canDeleteAdmins ?? false)
                            ? PopupMenuButton(
                                itemBuilder: (context) => [
                                  PopupMenuItem(
                                    child: ListTile(
                                      leading: Icon(
                                        admin.isActive
                                            ? Icons.block
                                            : Icons.check_circle,
                                        size: 20,
                                      ),
                                      title: Text(
                                        admin.isActive ? 'Désactiver' : 'Activer',
                                      ),
                                    ),
                                    onTap: () {
                                      Navigator.pop(context);
                                      _toggleAdminStatus(admin);
                                    },
                                  ),
                                  const PopupMenuItem(
                                    child: Divider(),
                                  ),
                                  PopupMenuItem(
                                    child: const ListTile(
                                      leading: Icon(Icons.delete, color: Colors.red, size: 20),
                                      title: Text(
                                        'Supprimer',
                                        style: TextStyle(color: Colors.red),
                                      ),
                                    ),
                                    onTap: () {
                                      Navigator.pop(context);
                                      _deleteAdmin(admin);
                                    },
                                  ),
                                ],
                              )
                            : null,
                      ),
                    );
                  },
                );
    
    if (widget.embedded) {
      return Stack(
        children: [
          body,
          if (_currentAdmin?.canCreateAdmins ?? false)
            Positioned(
              right: 16,
              bottom: 16,
              child: FloatingActionButton(
                onPressed: _showCreateAdminDialog,
                child: const Icon(Icons.person_add),
              ),
            ),
        ],
      );
    }
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestion des Administrateurs'),
        actions: [
          if (_currentAdmin?.canCreateAdmins ?? false)
            IconButton(
              icon: const Icon(Icons.person_add),
              onPressed: _showCreateAdminDialog,
              tooltip: 'Créer un administrateur',
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadAdmins,
            tooltip: 'Actualiser',
          ),
        ],
      ),
      body: body,
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final difference = now.difference(date);

    if (difference.inDays == 0) {
      if (difference.inHours == 0) {
        return 'Il y a ${difference.inMinutes} minutes';
      }
      return 'Il y a ${difference.inHours} heures';
    }
    if (difference.inDays == 1) return 'Hier';
    if (difference.inDays < 7) return 'Il y a ${difference.inDays} jours';

    return '${date.day}/${date.month}/${date.year}';
  }
}
