import 'package:flutter/material.dart';
import 'package:yiika_app/core/services/supabase_service.dart';
import 'package:yiika_app/core/services/admin_log_service.dart';
import 'package:yiika_app/features/payments/domain/payment_model.dart';
import 'package:intl/intl.dart';

class PaymentsManagementPage extends StatefulWidget {
  const PaymentsManagementPage({super.key});

  @override
  State<PaymentsManagementPage> createState() => _PaymentsManagementPageState();
}

class _PaymentsManagementPageState extends State<PaymentsManagementPage> {
  final _supabase = SupabaseService.client;
  List<PaymentModel> _payments = [];
  List<PaymentModel> _filteredPayments = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _statusFilter = 'all';
  String _methodFilter = 'all';

  @override
  void initState() {
    super.initState();
    _loadPayments();
  }

  Future<void> _loadPayments() async {
    setState(() => _isLoading = true);

    try {
      final response = await _supabase.from('payments').select('''
        *,
        order:order_id(id, customer_id),
        customer:user_id(full_name, email, phone)
      ''').order('created_at', ascending: false);

      _payments = (response as List).map((json) => PaymentModel.fromJson(json)).toList();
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
    _filteredPayments = _payments.where((payment) {
      // Search filter
      if (_searchQuery.isNotEmpty) {
        final searchLower = _searchQuery.toLowerCase();
        final matchesSearch = payment.transactionId?.toLowerCase().contains(searchLower) == true ||
            payment.orderId.toLowerCase().contains(searchLower);
        if (!matchesSearch) return false;
      }

      // Status filter
      if (_statusFilter != 'all') {
        if (payment.status != _statusFilter) return false;
      }

      // Payment method filter
      if (_methodFilter != 'all') {
        if (payment.paymentMethod != _methodFilter) return false;
      }

      return true;
    }).toList();

    setState(() {});
  }

  Future<void> _verifyPayment(PaymentModel payment) async {
    final adminId = _supabase.auth.currentUser?.id;

    try {
      await _supabase.from('payments').update({
        'status': 'completed',
        'verified_at': DateTime.now().toIso8601String(),
      }).eq('id', payment.id);

      // Log action
      if (adminId != null) {
        await AdminLogService.logUpdate(
          adminId: adminId,
          targetType: 'payment',
          targetId: payment.id,
          category: AdminLogService.categoryPayments,
          oldData: {'status': payment.status},
          newData: {'status': 'completed'},
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Paiement vérifié avec succès'),
            backgroundColor: Colors.green,
          ),
        );
      }

      _loadPayments();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    }
  }

  Future<void> _refundPayment(PaymentModel payment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmer le remboursement'),
        content: Text(
          'Êtes-vous sûr de vouloir rembourser ce paiement?\n\n'
          'Montant: ${payment.amount} FCFA\n'
          'Méthode: ${payment.paymentMethod}\n\n'
          'Cette action est irréversible.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Rembourser'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final adminId = _supabase.auth.currentUser?.id;

    try {
      await _supabase.from('payments').update({
        'status': 'refunded',
        'refunded_at': DateTime.now().toIso8601String(),
      }).eq('id', payment.id);

      // Log action
      if (adminId != null) {
        await AdminLogService.logUpdate(
          adminId: adminId,
          targetType: 'payment',
          targetId: payment.id,
          category: AdminLogService.categoryPayments,
          oldData: {'status': payment.status},
          newData: {'status': 'refunded'},
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Paiement remboursé'),
            backgroundColor: Colors.orange,
          ),
        );
      }

      _loadPayments();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    }
  }

  void _showPaymentDetails(PaymentModel payment) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Détails du paiement'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Status badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _getStatusColor(payment.status),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _getStatusLabel(payment.status),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _buildDetailRow('Montant', '${payment.amount} FCFA'),
              _buildDetailRow('Méthode', payment.paymentMethod),
              if (payment.transactionId != null)
                _buildDetailRow('Transaction ID', payment.transactionId!),
              _buildDetailRow('Commande', '#${payment.orderId.substring(0, 8).toUpperCase()}'),
              _buildDetailRow(
                'Date',
                DateFormat('dd/MM/yyyy à HH:mm').format(payment.createdAt.toLocal()),
              ),
              if (payment.verifiedAt != null)
                _buildDetailRow(
                  'Vérifié le',
                  DateFormat('dd/MM/yyyy à HH:mm').format(payment.verifiedAt!.toLocal()),
                ),
              if (payment.refundedAt != null)
                _buildDetailRow(
                  'Remboursé le',
                  DateFormat('dd/MM/yyyy à HH:mm').format(payment.refundedAt!.toLocal()),
                ),
            ],
          ),
        ),
        actions: [
          if (payment.status == 'pending')
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _verifyPayment(payment);
              },
              child: const Text('Vérifier'),
            ),
          if (payment.status == 'completed')
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _refundPayment(payment);
              },
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('Rembourser'),
            ),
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
            width: 120,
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

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending':
        return Colors.orange;
      case 'completed':
        return Colors.green;
      case 'failed':
        return Colors.red;
      case 'refunded':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  String _getStatusLabel(String status) {
    switch (status) {
      case 'pending':
        return 'EN ATTENTE';
      case 'completed':
        return 'COMPLÉTÉ';
      case 'failed':
        return 'ÉCHOUÉ';
      case 'refunded':
        return 'REMBOURSÉ';
      default:
        return status.toUpperCase();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Calculate totals
    final totalAmount = _filteredPayments.fold<double>(
      0,
      (sum, payment) => sum + (payment.status == 'completed' ? payment.amount : 0),
    );
    final pendingAmount = _filteredPayments.fold<double>(
      0,
      (sum, payment) => sum + (payment.status == 'pending' ? payment.amount : 0),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestion des Paiements'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadPayments,
            tooltip: 'Actualiser',
          ),
        ],
      ),
      body: Column(
        children: [
          // Summary cards
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.grey[100],
            child: Row(
              children: [
                Expanded(
                  child: Card(
                    color: Colors.green[50],
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Complétés',
                            style: TextStyle(color: Colors.green[700], fontSize: 12),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${totalAmount.toStringAsFixed(0)} FCFA',
                            style: TextStyle(
                              color: Colors.green[700],
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Card(
                    color: Colors.orange[50],
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'En attente',
                            style: TextStyle(color: Colors.orange[700], fontSize: 12),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${pendingAmount.toStringAsFixed(0)} FCFA',
                            style: TextStyle(
                              color: Colors.orange[700],
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Search and filters
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.grey[100],
            child: Column(
              children: [
                TextField(
                  decoration: InputDecoration(
                    hintText: 'Rechercher par transaction ou commande...',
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
                Row(
                  children: [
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
                          DropdownMenuItem(value: 'pending', child: Text('En attente')),
                          DropdownMenuItem(value: 'completed', child: Text('Complétés')),
                          DropdownMenuItem(value: 'failed', child: Text('Échoués')),
                          DropdownMenuItem(value: 'refunded', child: Text('Remboursés')),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            _statusFilter = value;
                            _applyFilters();
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _methodFilter,
                        decoration: InputDecoration(
                          labelText: 'Méthode',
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
                          DropdownMenuItem(value: 'all', child: Text('Toutes')),
                          DropdownMenuItem(value: 'orange_money', child: Text('Orange Money')),
                          DropdownMenuItem(value: 'moov_money', child: Text('Moov Money')),
                          DropdownMenuItem(value: 'wave', child: Text('Wave')),
                          DropdownMenuItem(value: 'telecel_money', child: Text('Telecel Money')),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            _methodFilter = value;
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
                  '${_filteredPayments.length} paiement(s) trouvé(s)',
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),

          // Payments list
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _filteredPayments.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.payment_outlined, size: 64, color: Colors.grey[400]),
                            const SizedBox(height: 16),
                            Text(
                              'Aucun paiement trouvé',
                              style: TextStyle(color: Colors.grey[600], fontSize: 16),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _filteredPayments.length,
                        itemBuilder: (context, index) {
                          final payment = _filteredPayments[index];
                          return _buildPaymentCard(payment);
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentCard(PaymentModel payment) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => _showPaymentDetails(payment),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${payment.amount} FCFA',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          payment.paymentMethod,
                          style: TextStyle(color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _getStatusColor(payment.status),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _getStatusLabel(payment.status),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.shopping_cart, size: 16, color: Colors.grey),
                      const SizedBox(width: 4),
                      Text(
                        '#${payment.orderId.substring(0, 8).toUpperCase()}',
                        style: TextStyle(color: Colors.grey[600], fontSize: 14),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const Icon(Icons.calendar_today, size: 16, color: Colors.grey),
                      const SizedBox(width: 4),
                      Text(
                        DateFormat('dd/MM/yyyy HH:mm').format(payment.createdAt.toLocal()),
                        style: TextStyle(color: Colors.grey[600], fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
