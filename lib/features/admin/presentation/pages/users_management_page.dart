import 'package:flutter/material.dart';
import 'package:yiika_app/core/services/supabase_service.dart';
import 'package:yiika_app/core/services/admin_log_service.dart';
import 'package:yiika_app/features/auth/domain/user_model.dart';
import 'package:intl/intl.dart';

class UsersManagementPage extends StatefulWidget {
  final bool embedded;
  
  const UsersManagementPage({super.key, this.embedded = false});

  @override
  State<UsersManagementPage> createState() => _UsersManagementPageState();
}

class _UsersManagementPageState extends State<UsersManagementPage> {
  final _supabase = SupabaseService.client;
  List<UserModel> _users = [];
  List<UserModel> _filteredUsers = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _userTypeFilter = 'all'; // all, customer, vendor
  String _statusFilter = 'all'; // all, active, banned

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    setState(() => _isLoading = true);

    try {
      var query = _supabase.from('users').select();

      final response = await query;

      _users = (response as List).map((json) => UserModel.fromJson(json)).toList();
      _applyFilters();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _applyFilters() {
    _filteredUsers = _users.where((user) {
      // Search filter
      if (_searchQuery.isNotEmpty) {
        final searchLower = _searchQuery.toLowerCase();
        final matchesSearch = user.fullName.toLowerCase().contains(searchLower) ||
            user.email.toLowerCase().contains(searchLower) ||
            (user.phone?.toLowerCase().contains(searchLower) ?? false);
        if (!matchesSearch) return false;
      }

      // User type filter
      if (_userTypeFilter != 'all') {
        if (user.userType != _userTypeFilter) return false;
      }

      // Status filter
      if (_statusFilter != 'all') {
        final isActive = user.isBanned != true;
        if (_statusFilter == 'active' && !isActive) return false;
        if (_statusFilter == 'banned' && isActive) return false;
      }

      return true;
    }).toList();

    // Sort by creation date (newest first)
    _filteredUsers.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    setState(() {});
  }

  Future<void> _toggleBanUser(UserModel user) async {
    final willBan = !(user.isBanned ?? false);
    final adminId = _supabase.auth.currentUser?.id;

    try {
      await _supabase.from('users').update({
        'is_banned': willBan,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', user.id);

      // Log action
      if (adminId != null) {
        await AdminLogService.logUpdate(
          adminId: adminId,
          targetType: 'user',
          targetId: user.id,
          category: AdminLogService.categoryUsers,
          oldData: {'is_banned': !willBan},
          newData: {'is_banned': willBan},
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              willBan
                  ? '${user.fullName} a été banni'
                  : '${user.fullName} a été débanni',
            ),
            backgroundColor: willBan ? Colors.red : Colors.green,
          ),
        );
      }

      _loadUsers();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    }
  }

  Future<void> _deleteUser(UserModel user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmer la suppression'),
        content: Text(
          'Êtes-vous sûr de vouloir supprimer ${user.fullName}?\n\n'
          'Cette action est irréversible et supprimera:\n'
          '• Le compte utilisateur\n'
          '• Toutes ses données\n'
          '• Ses commandes\n'
          '• Ses produits (si vendeur)',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final adminId = _supabase.auth.currentUser?.id;

    try {
      await _supabase.from('users').delete().eq('id', user.id);

      // Log action
      if (adminId != null) {
        await AdminLogService.logDelete(
          adminId: adminId,
          targetType: 'user',
          targetId: user.id,
          category: AdminLogService.categoryUsers,
          data: user.toJson(),
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${user.fullName} a été supprimé'),
            backgroundColor: Colors.red,
          ),
        );
      }

      _loadUsers();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    }
  }

  void _showUserDetails(UserModel user) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(user.fullName),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildDetailRow('Email', user.email),
              _buildDetailRow('Téléphone', user.phone ?? 'Non renseigné'),
              _buildDetailRow('Type', user.userType == 'customer' ? 'Client' : 'Vendeur'),
              _buildDetailRow(
                'Statut',
                user.isBanned == true ? '🔴 Banni' : '🟢 Actif',
              ),
              _buildDetailRow(
                'Inscription',
                DateFormat('dd/MM/yyyy à HH:mm').format(user.createdAt.toLocal()),
              ),
              if (user.profileImageUrl != null) ...[
                const SizedBox(height: 16),
                const Text('Photo de profil:', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    user.profileImageUrl!,
                    height: 150,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        const Icon(Icons.broken_image, size: 100),
                  ),
                ),
              ],
              if (user.userType == 'vendor' && user.storeName != null) ...[
                const Divider(height: 32),
                const Text(
                  'Informations boutique',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 8),
                _buildDetailRow('Nom boutique', user.storeName!),
                if (user.storeDescription != null)
                  _buildDetailRow('Description', user.storeDescription!),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(
            child: Text(value),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        // Search and filters
        Container(
          padding: const EdgeInsets.all(16),
          color: Colors.grey[100],
          child: Column(
            children: [
              // Search bar
              TextField(
                decoration: InputDecoration(
                  hintText: 'Rechercher par nom, email ou téléphone...',
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  filled: true,
                  fillColor: Colors.white,
                ),
                onChanged: (value) {
                  _searchQuery = value;
                  _applyFilters();
                },
              ),
              const SizedBox(height: 12),
              // Filters row
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _userTypeFilter,
                      decoration: InputDecoration(
                        labelText: 'Type utilisateur',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'all', child: Text('Tous')),
                        DropdownMenuItem(value: 'customer', child: Text('Clients')),
                        DropdownMenuItem(value: 'vendor', child: Text('Vendeurs')),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          _userTypeFilter = value;
                          _applyFilters();
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _statusFilter,
                      decoration: InputDecoration(
                        labelText: 'Statut',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'all', child: Text('Tous')),
                        DropdownMenuItem(value: 'active', child: Text('Actifs')),
                        DropdownMenuItem(value: 'banned', child: Text('Bannis')),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          _statusFilter = value;
                          _applyFilters();
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Results count
        Container(
          padding: const EdgeInsets.all(12),
          color: Colors.blue[50],
          child: Row(
            children: [
              const Icon(Icons.info_outline, size: 20, color: Colors.blue),
              const SizedBox(width: 8),
              Text(
                '${_filteredUsers.length} utilisateur(s) trouvé(s)',
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),

        // Users list
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _filteredUsers.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.people_outline, size: 64, color: Colors.grey[400]),
                          const SizedBox(height: 16),
                          Text(
                            'Aucun utilisateur trouvé',
                            style: TextStyle(color: Colors.grey[600], fontSize: 16),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      itemCount: _filteredUsers.length,
                      itemBuilder: (context, index) {
                        final user = _filteredUsers[index];
                        return _buildUserCard(user);
                      },
                    ),
        ),
      ],
    );
    
    // Mode embedded: pas de Scaffold
    if (widget.embedded) {
      return body;
    }
    
    // Mode standalone: avec Scaffold et AppBar
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestion des Utilisateurs'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadUsers,
            tooltip: 'Actualiser',
          ),
        ],
      ),
      body: body,
    );
  }

  Widget _buildUserCard(UserModel user) {
    final isBanned = user.isBanned ?? false;
    final isVendor = user.userType == 'vendor';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isBanned
              ? Colors.red[100]
              : (isVendor ? Colors.purple[100] : Colors.blue[100]),
          child: Icon(
            isVendor ? Icons.store : Icons.person,
            color: isBanned
                ? Colors.red
                : (isVendor ? Colors.purple : Colors.blue),
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                user.fullName,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  decoration: isBanned ? TextDecoration.lineThrough : null,
                  color: isBanned ? Colors.grey : null,
                ),
              ),
            ),
            if (isBanned)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.red[100],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'BANNI',
                  style: TextStyle(
                    color: Colors.red,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(user.email),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  isVendor ? Icons.store : Icons.shopping_bag,
                  size: 14,
                  color: Colors.grey,
                ),
                const SizedBox(width: 4),
                Text(
                  isVendor ? 'Vendeur' : 'Client',
                  style: TextStyle(color: Colors.grey[600], fontSize: 12),
                ),
                const SizedBox(width: 12),
                Icon(Icons.calendar_today, size: 14, color: Colors.grey),
                const SizedBox(width: 4),
                Text(
                  DateFormat('dd/MM/yyyy').format(user.createdAt.toLocal()),
                  style: TextStyle(color: Colors.grey[600], fontSize: 12),
                ),
              ],
            ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (value) {
            switch (value) {
              case 'view':
                _showUserDetails(user);
                break;
              case 'ban':
                _toggleBanUser(user);
                break;
              case 'reset_password':
                _resetUserPassword(user);
                break;
              case 'delete':
                _deleteUser(user);
                break;
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'view',
              child: Row(
                children: [
                  Icon(Icons.visibility, size: 20),
                  SizedBox(width: 8),
                  Text('Voir détails'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'reset_password',
              child: Row(
                children: [
                  Icon(Icons.lock_reset, size: 20, color: Colors.blue),
                  SizedBox(width: 8),
                  Text('Réinitialiser mot de passe'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'ban',
              child: Row(
                children: [
                  Icon(
                    isBanned ? Icons.check_circle : Icons.block,
                    size: 20,
                    color: isBanned ? Colors.green : Colors.orange,
                  ),
                  const SizedBox(width: 8),
                  Text(isBanned ? 'Débannir' : 'Bannir'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'delete',
              child: Row(
                children: [
                  Icon(Icons.delete, size: 20, color: Colors.red),
                  SizedBox(width: 8),
                  Text('Supprimer', style: TextStyle(color: Colors.red)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _resetUserPassword(UserModel user) async {
    final passwordController = TextEditingController();
    final confirmPasswordController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool isLoading = false;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.lock_reset, color: Colors.blue),
              const SizedBox(width: 8),
              const Text('Nouveau mot de passe'),
            ],
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Utilisateur: ${user.fullName}'),
                Text(
                  user.email,
                  style: TextStyle(color: Colors.grey[600], fontSize: 13),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Nouveau mot de passe',
                    prefixIcon: Icon(Icons.lock),
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.length < 6) {
                      return 'Minimum 6 caractères';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: confirmPasswordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Confirmer le mot de passe',
                    prefixIcon: Icon(Icons.lock_outline),
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value != passwordController.text) {
                      return 'Les mots de passe ne correspondent pas';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isLoading ? null : () => Navigator.pop(context, false),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: isLoading
                  ? null
                  : () async {
                      if (formKey.currentState!.validate()) {
                        setState(() => isLoading = true);
                        
                        try {
                          // Appeler la Edge Function pour changer le mot de passe
                          final response = await _supabase.functions.invoke(
                            'reset-password',
                            body: {
                              'userId': user.id,
                              'newPassword': passwordController.text,
                            },
                          );
                          
                          if (response.status == 200) {
                            Navigator.pop(context, true);
                          } else {
                            final error = response.data?['error'] ?? 'Erreur inconnue';
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Erreur: $error'), backgroundColor: Colors.red),
                            );
                            setState(() => isLoading = false);
                          }
                        } catch (e) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
                          );
                          setState(() => isLoading = false);
                        }
                      }
                    },
              child: isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Changer'),
            ),
          ],
        ),
      ),
    );

    if (result == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Mot de passe de ${user.fullName} mis à jour'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }
}
