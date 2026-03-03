import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/services/admin_log_service.dart';

class AdminActivityLogsPage extends StatefulWidget {
  final bool embedded;
  
  const AdminActivityLogsPage({super.key, this.embedded = false});

  @override
  State<AdminActivityLogsPage> createState() => _AdminActivityLogsPageState();
}

class _AdminActivityLogsPageState extends State<AdminActivityLogsPage> {
  List<Map<String, dynamic>> _logs = [];
  bool _isLoading = true;
  String? _selectedCategory;
  DateTime? _startDate;
  DateTime? _endDate;

  final List<String> _categories = [
    'Tous',
    AdminLogService.categoryAuth,
    AdminLogService.categoryAdmins,
    AdminLogService.categoryUsers,
    AdminLogService.categoryProducts,
    AdminLogService.categoryOrders,
    AdminLogService.categoryPayments,
    AdminLogService.categoryReports,
    AdminLogService.categorySettings,
  ];

  @override
  void initState() {
    super.initState();
    _loadLogs();
  }

  Future<void> _loadLogs() async {
    setState(() => _isLoading = true);

    try {
      final logs = await AdminLogService.getAdminLogs(
        category: _selectedCategory == 'Tous' ? null : _selectedCategory,
        startDate: _startDate,
        endDate: _endDate,
        limit: 100,
      );

      setState(() {
        _logs = logs;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: ${e.toString()}')),
        );
      }
      setState(() => _isLoading = false);
    }
  }

  Future<void> _selectDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now(),
      initialDateRange: _startDate != null && _endDate != null
          ? DateTimeRange(start: _startDate!, end: _endDate!)
          : null,
    );

    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
      });
      _loadLogs();
    }
  }

  void _clearFilters() {
    setState(() {
      _selectedCategory = null;
      _startDate = null;
      _endDate = null;
    });
    _loadLogs();
  }

  Color _getActionColor(String action) {
    if (action.contains('login')) return Colors.green;
    if (action.contains('logout')) return Colors.grey;
    if (action.contains('create')) return Colors.blue;
    if (action.contains('update')) return Colors.orange;
    if (action.contains('delete')) return Colors.red;
    return Colors.purple;
  }

  IconData _getActionIcon(String action) {
    if (action.contains('login')) return Icons.login;
    if (action.contains('logout')) return Icons.logout;
    if (action.contains('create')) return Icons.add_circle;
    if (action.contains('update')) return Icons.edit;
    if (action.contains('delete')) return Icons.delete;
    return Icons.info;
  }

  String _getCategoryLabel(String category) {
    switch (category) {
      case AdminLogService.categoryAuth:
        return 'Authentification';
      case AdminLogService.categoryAdmins:
        return 'Administrateurs';
      case AdminLogService.categoryUsers:
        return 'Utilisateurs';
      case AdminLogService.categoryProducts:
        return 'Produits';
      case AdminLogService.categoryOrders:
        return 'Commandes';
      case AdminLogService.categoryPayments:
        return 'Paiements';
      case AdminLogService.categoryReports:
        return 'Rapports';
      case AdminLogService.categorySettings:
        return 'Paramètres';
      default:
        return category;
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        // Filtres
        Container(
          padding: const EdgeInsets.all(16.0),
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: Column(
            children: [
              // Filtre par catégorie
              DropdownButtonFormField<String>(
                value: _selectedCategory,
                decoration: const InputDecoration(
                  labelText: 'Catégorie',
                  prefixIcon: Icon(Icons.category),
                ),
                items: _categories.map((category) {
                  return DropdownMenuItem(
                    value: category == 'Tous' ? null : category,
                    child: Text(
                      category == 'Tous' ? 'Toutes les catégories' : _getCategoryLabel(category),
                    ),
                  );
                }).toList(),
                onChanged: (value) {
                  setState(() => _selectedCategory = value);
                  _loadLogs();
                },
              ),
              
              // Affichage de la plage de dates
              if (_startDate != null && _endDate != null) ...[
                const SizedBox(height: 8),
                Chip(
                  avatar: const Icon(Icons.date_range, size: 18),
                  label: Text(
                    '${DateFormat('dd/MM/yyyy').format(_startDate!)} - ${DateFormat('dd/MM/yyyy').format(_endDate!)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  onDeleted: () {
                    setState(() {
                      _startDate = null;
                      _endDate = null;
                    });
                    _loadLogs();
                  },
                ),
              ],
            ],
          ),
        ),

        // Liste des logs
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _logs.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.history,
                            size: 64,
                            color: Colors.grey[400],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Aucune activité trouvée',
                            style: TextStyle(
                              fontSize: 16,
                              color: Colors.grey[600],
                            ),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadLogs,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16.0),
                        itemCount: _logs.length,
                        itemBuilder: (context, index) {
                          final log = _logs[index];
                          final createdAt = DateTime.parse(log['created_at']);
                          
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12.0),
                            child: ExpansionTile(
                              leading: CircleAvatar(
                                backgroundColor: _getActionColor(log['action']),
                                child: Icon(
                                  _getActionIcon(log['action']),
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                log['action'],
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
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
                                          _getCategoryLabel(log['category']),
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Theme.of(context).colorScheme.primary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        DateFormat('dd/MM/yyyy HH:mm').format(createdAt),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey[600],
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (log['description'] != null) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      log['description'],
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Colors.grey[700],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              children: [
                                Padding(
                                  padding: const EdgeInsets.all(16.0),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      _buildDetailRow('Admin ID', log['admin_id']),
                                      if (log['target_type'] != null)
                                        _buildDetailRow('Type de cible', log['target_type']),
                                      if (log['target_id'] != null)
                                        _buildDetailRow('ID de cible', log['target_id']),
                                      if (log['ip_address'] != null)
                                        _buildDetailRow('Adresse IP', log['ip_address']),
                                      if (log['user_agent'] != null)
                                        _buildDetailRow('User Agent', log['user_agent']),
                                      if (log['changes'] != null) ...[
                                        const Divider(),
                                        const Text(
                                          'Changements:',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Container(
                                          padding: const EdgeInsets.all(12.0),
                                          decoration: BoxDecoration(
                                            color: Colors.grey[100],
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            log['changes'].toString(),
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontFamily: 'monospace',
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
    
    if (widget.embedded) {
      return body;
    }
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Historique d\'activité'),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: _selectDateRange,
            tooltip: 'Filtrer par date',
          ),
          if (_selectedCategory != null || _startDate != null)
            IconButton(
              icon: const Icon(Icons.clear),
              onPressed: _clearFilters,
              tooltip: 'Effacer les filtres',
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadLogs,
            tooltip: 'Actualiser',
          ),
        ],
      ),
      body: body,
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
