import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/group_purchase_service.dart';

class GroupPurchasePaymentPage extends StatefulWidget {
  final String groupPurchaseId;

  const GroupPurchasePaymentPage({super.key, required this.groupPurchaseId});

  @override
  State<GroupPurchasePaymentPage> createState() =>
      _GroupPurchasePaymentPageState();
}

class _GroupPurchasePaymentPageState extends State<GroupPurchasePaymentPage> {
  final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  bool _isProcessing = false;
  Map<String, dynamic>? _paymentStatus;
  Map<String, dynamic>? _canPayResult;

  // Pour le paiement
  String _selectedPaymentMethod = 'wave';
  final _amountController = TextEditingController();
  bool _payForAll = false;

  @override
  void initState() {
    super.initState();
    _loadPaymentStatus();
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _loadPaymentStatus() async {
    setState(() => _isLoading = true);

    try {
      final status = await GroupPurchaseService.getGroupPaymentStatus(
        widget.groupPurchaseId,
      );
      final canPay = await GroupPurchaseService.canPayForGroup(
        widget.groupPurchaseId,
      );

      if (mounted) {
        setState(() {
          _paymentStatus = status;
          _canPayResult = canPay;
          _isLoading = false;

          // Pré-remplir le montant avec ce que l'utilisateur doit
          if (canPay['my_remaining'] != null) {
            _amountController.text = (canPay['my_remaining'] as num)
                .toInt()
                .toString();
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _processPayment() async {
    final amount = double.tryParse(_amountController.text);
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez entrer un montant valide'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isProcessing = true);

    // Simuler l'intégration paiement mobile (Wave, Orange Money, etc.)
    // Dans une vraie implémentation, vous appelleriez l'API de paiement ici
    final paymentReference = 'PAY${DateTime.now().millisecondsSinceEpoch}';

    try {
      final result = await GroupPurchaseService.recordGroupPayment(
        groupPurchaseId: widget.groupPurchaseId,
        amount: amount,
        paymentReference: paymentReference,
        targetUserIds: _payForAll ? null : [_supabase.auth.currentUser!.id],
      );

      if (mounted) {
        setState(() => _isProcessing = false);

        if (result['success'] == true) {
          final isFullyPaid = result['is_fully_paid'] == true;

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isFullyPaid
                    ? '🎉 Paiement complet ! Les commandes sont créées.'
                    : '✅ Paiement enregistré : ${amount.toInt()} FCFA',
              ),
              backgroundColor: Colors.green,
            ),
          );

          if (isFullyPaid) {
            // Retourner à la page des achats groupés
            context.pop();
          } else {
            // Rafraîchir le statut
            _loadPaymentStatus();
          }
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Erreur: ${result['error']}'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        title: const Text('Paiement Achat Groupé'),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _paymentStatus == null || _paymentStatus!['success'] != true
          ? _buildErrorState()
          : _buildPaymentContent(),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 64, color: Colors.red),
          const SizedBox(height: 16),
          Text(
            _paymentStatus?['error'] ?? 'Erreur de chargement',
            style: const TextStyle(color: Colors.red),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _loadPaymentStatus,
            child: const Text('Réessayer'),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentContent() {
    final status = _paymentStatus!;
    final totalAmount = (status['total_amount'] as num).toDouble();
    final paidAmount = (status['paid_amount'] as num).toDouble();
    final remainingAmount = (status['remaining_amount'] as num).toDouble();
    final participants = status['participants'] as List? ?? [];
    final isFullyPaid = status['is_fully_paid'] == true;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // En-tête produit
          _buildProductHeader(),
          const SizedBox(height: 20),

          // Résumé des montants
          _buildAmountSummary(totalAmount, paidAmount, remainingAmount),
          const SizedBox(height: 20),

          // Barre de progression
          _buildProgressBar(paidAmount, totalAmount),
          const SizedBox(height: 24),

          // Liste des participants avec statut de paiement
          _buildParticipantsList(participants),
          const SizedBox(height: 24),

          // Section paiement (si pas entièrement payé)
          if (!isFullyPaid && _canPayResult?['canPay'] == true) ...[
            _buildPaymentSection(),
          ] else if (isFullyPaid) ...[
            _buildSuccessMessage(),
          ],
        ],
      ),
    );
  }

  Widget _buildProductHeader() {
    final status = _paymentStatus!;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 10),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.primaryColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.shopping_bag,
              color: AppTheme.primaryColor,
              size: 32,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status['product_name'] ?? 'Produit',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Code: ${status['share_code']}',
                  style: TextStyle(color: Colors.grey[600]),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.orange[100],
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'Achat Groupé',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.orange[800],
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAmountSummary(double total, double paid, double remaining) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppTheme.primaryColor,
            AppTheme.primaryColor.withOpacity(0.8),
          ],
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildAmountItem('Total', total, Colors.white70),
              _buildAmountItem('Payé', paid, Colors.green[200]!),
              _buildAmountItem('Reste', remaining, Colors.orange[200]!),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.people, color: Colors.white70, size: 16),
              const SizedBox(width: 4),
              Text(
                '${_paymentStatus!['participants_count']} participants × ${(_paymentStatus!['unit_price'] as num).toInt()} FCFA',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAmountItem(String label, double amount, Color color) {
    return Column(
      children: [
        Text(label, style: TextStyle(color: color, fontSize: 12)),
        const SizedBox(height: 4),
        Text(
          '${amount.toInt()} FCFA',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildProgressBar(double paid, double total) {
    final progress = total > 0 ? (paid / total).clamp(0.0, 1.0) : 0.0;
    final percentage = (progress * 100).toInt();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Progression des paiements',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              '$percentage%',
              style: TextStyle(
                color: percentage == 100 ? Colors.green : AppTheme.primaryColor,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 12,
            backgroundColor: Colors.grey[200],
            valueColor: AlwaysStoppedAnimation<Color>(
              percentage == 100 ? Colors.green : AppTheme.primaryColor,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildParticipantsList(List participants) {
    final currentUserId = _supabase.auth.currentUser?.id;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Statut des paiements',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        ...participants.map((p) {
          final isPaid = p['payment_status'] == 'paid';
          final isCurrentUser = p['user_id'] == currentUserId;
          final amountToPay = (p['amount_to_pay'] as num?)?.toDouble() ?? 0;
          final amountPaid = (p['amount_paid'] as num?)?.toDouble() ?? 0;

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isCurrentUser
                    ? AppTheme.primaryColor
                    : Colors.grey[200]!,
                width: isCurrentUser ? 2 : 1,
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: isPaid
                      ? Colors.green[100]
                      : Colors.orange[100],
                  child: Icon(
                    isPaid ? Icons.check : Icons.hourglass_empty,
                    color: isPaid ? Colors.green : Colors.orange,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            p['user_name'] ?? 'Participant',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          if (isCurrentUser) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryColor,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'Vous',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isPaid
                            ? '✅ Payé: ${amountPaid.toInt()} FCFA'
                            : '⏳ À payer: ${amountToPay.toInt()} FCFA',
                        style: TextStyle(
                          color: isPaid ? Colors.green : Colors.orange,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isPaid ? Colors.green[100] : Colors.orange[100],
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    isPaid ? 'Payé' : 'En attente',
                    style: TextStyle(
                      color: isPaid ? Colors.green[700] : Colors.orange[700],
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  // Définition des méthodes de paiement mobile avec leurs couleurs de marque
  static final List<Map<String, dynamic>> _paymentMethods = [
    {
      'id': 'wave',
      'name': 'Wave',
      'color': const Color(0xFF1DC8ED),
      'gradient': [const Color(0xFF1DC8ED), const Color(0xFF0BA5C4)],
      'textColor': Colors.white,
      'icon': Icons.waves,
      'image': 'assets/icons/wave_logo.png',
      'description': 'Paiement instantané',
    },
    {
      'id': 'orange_money',
      'name': 'Orange Money',
      'color': const Color(0xFFFF6600),
      'gradient': [const Color(0xFFFF7F2A), const Color(0xFFFF5500)],
      'textColor': Colors.white,
      'icon': Icons.phone_android,
      'image': 'assets/icons/orange_money_logo.png',
      'description': 'Mobile Money Orange',
    },
    {
      'id': 'moov_money',
      'name': 'Moov Money',
      'color': const Color(0xFF0066B3),
      'gradient': [const Color(0xFF1A7DC4), const Color(0xFF004C8C)],
      'textColor': Colors.white,
      'icon': Icons.phone_iphone,
      'image': 'assets/icons/moov_money_logo.png',
      'description': 'Flooz Moov',
    },
    {
      'id': 'sank_money',
      'name': 'Sank Money',
      'color': const Color(0xFFE30613),
      'gradient': [const Color(0xFFFF1A1A), const Color(0xFFCC0000)],
      'textColor': Colors.white,
      'icon': Icons.account_balance_wallet,
      'image': 'assets/icons/sank_money_logo.png',
      'description': 'Paiement Sank',
    },
    {
      'id': 'ligdi_cash',
      'name': 'Ligdi Cash',
      'color': const Color(0xFF7CB342),
      'gradient': [const Color(0xFF8BC34A), const Color(0xFF689F38)],
      'textColor': Colors.white,
      'icon': Icons.monetization_on,
      'image': 'assets/icons/ligdi_cash_logo.png',
      'description': 'Paiement Ligdi',
    },
  ];

  Widget _buildPaymentSection() {
    final myRemaining =
        (_canPayResult?['my_remaining'] as num?)?.toDouble() ?? 0;
    final groupRemaining =
        (_canPayResult?['group_remaining'] as num?)?.toDouble() ?? 0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.15),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Titre section
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.payment_rounded,
                  color: AppTheme.primaryColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Paiement Mobile Money',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Sélectionnez votre opérateur',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.green[50],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lock, size: 12, color: Colors.green[700]),
                    const SizedBox(width: 4),
                    Text(
                      'Sécurisé',
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.green[700],
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Grille des méthodes de paiement
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 1.6,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: _paymentMethods.length,
            itemBuilder: (context, index) {
              final method = _paymentMethods[index];
              return _buildPaymentMethodCard(method);
            },
          ),
          const SizedBox(height: 24),

          // Montant avec design amélioré
          Container(
            decoration: BoxDecoration(
              color: Colors.grey[50],
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey[200]!),
            ),
            child: TextField(
              controller: _amountController,
              keyboardType: TextInputType.number,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                labelText: 'Montant à payer',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.all(16),
                suffixText: 'FCFA',
                suffixStyle: TextStyle(
                  color: Colors.grey[600],
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Boutons de montant rapide
          Row(
            children: [
              if (myRemaining > 0)
                Expanded(
                  child: _buildQuickAmountButton(
                    'Ma part',
                    myRemaining,
                    Icons.person,
                    AppTheme.primaryColor,
                  ),
                ),
              if (myRemaining > 0 &&
                  groupRemaining > 0 &&
                  groupRemaining != myRemaining)
                const SizedBox(width: 12),
              if (groupRemaining > 0 && groupRemaining != myRemaining)
                Expanded(
                  child: _buildQuickAmountButton(
                    'Tout payer',
                    groupRemaining,
                    Icons.group,
                    Colors.green,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),

          // Option payer pour tous
          if (groupRemaining > myRemaining) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _payForAll ? Colors.blue[50] : Colors.grey[50],
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _payForAll ? Colors.blue : Colors.grey[200]!,
                ),
              ),
              child: InkWell(
                onTap: () {
                  setState(() {
                    _payForAll = !_payForAll;
                    if (_payForAll) {
                      _amountController.text = groupRemaining
                          .toInt()
                          .toString();
                    } else {
                      _amountController.text = myRemaining.toInt().toString();
                    }
                  });
                },
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: _payForAll ? Colors.blue : Colors.white,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: _payForAll ? Colors.blue : Colors.grey[400]!,
                          width: 2,
                        ),
                      ),
                      child: _payForAll
                          ? const Icon(
                              Icons.check,
                              size: 16,
                              color: Colors.white,
                            )
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '🎁 Payer pour tout le groupe',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Soyez généreux et couvrez les autres participants !',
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
            ),
            const SizedBox(height: 16),
          ],

          // Bouton payer
          _buildPayButton(),
        ],
      ),
    );
  }

  Widget _buildPaymentMethodCard(Map<String, dynamic> method) {
    final isSelected = _selectedPaymentMethod == method['id'];
    final gradientColors = method['gradient'] as List<Color>;

    return GestureDetector(
      onTap: () => setState(() => _selectedPaymentMethod = method['id']),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          gradient: isSelected
              ? LinearGradient(
                  colors: gradientColors,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: isSelected ? null : Colors.grey[100],
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? gradientColors[0] : Colors.grey[300]!,
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: gradientColors[0].withOpacity(0.4),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Stack(
          children: [
            // Coche de sélection
            if (isSelected)
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.check_circle,
                    size: 16,
                    color: gradientColors[0],
                  ),
                ),
              ),
            // Contenu
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Logo réel ou Icône de fallback
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Colors.white
                          : (method['color'] as Color).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: method['image'] != null
                          ? [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.1),
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: method['image'] != null
                          ? Image.asset(
                              method['image'] as String,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => Icon(
                                method['icon'] as IconData,
                                size: 22,
                                color: method['color'] as Color,
                              ),
                            )
                          : Icon(
                              method['icon'] as IconData,
                              size: 22,
                              color: method['color'] as Color,
                            ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    method['name'],
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: isSelected ? method['textColor'] : Colors.black87,
                    ),
                  ),
                  Text(
                    method['description'],
                    style: TextStyle(
                      fontSize: 10,
                      color: isSelected
                          ? (method['textColor'] as Color).withOpacity(0.8)
                          : Colors.grey[600],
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

  Widget _buildQuickAmountButton(
    String label,
    double amount,
    IconData icon,
    Color color,
  ) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _amountController.text = amount.toInt().toString(),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          decoration: BoxDecoration(
            border: Border.all(color: color.withOpacity(0.3)),
            borderRadius: BorderRadius.circular(12),
            color: color.withOpacity(0.05),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      color: color,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    '${amount.toInt()} FCFA',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPayButton() {
    // Trouver la méthode sélectionnée pour afficher son style
    final selectedMethod = _paymentMethods.firstWhere(
      (m) => m['id'] == _selectedPaymentMethod,
      orElse: () => _paymentMethods[0],
    );
    final gradientColors = selectedMethod['gradient'] as List<Color>;

    return Container(
      width: double.infinity,
      height: 56,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: _isProcessing
              ? [Colors.grey[400]!, Colors.grey[500]!]
              : gradientColors,
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: _isProcessing
            ? null
            : [
                BoxShadow(
                  color: gradientColors[0].withOpacity(0.4),
                  blurRadius: 12,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _isProcessing ? null : _processPayment,
          borderRadius: BorderRadius.circular(16),
          child: Center(
            child: _isProcessing
                ? const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(width: 12),
                      Text(
                        'Traitement en cours...',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.lock_outline,
                        color: selectedMethod['textColor'],
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'PAYER AVEC ${selectedMethod['name'].toString().toUpperCase()}',
                        style: TextStyle(
                          color: selectedMethod['textColor'],
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildSuccessMessage() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.green[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green[200]!),
      ),
      child: Column(
        children: [
          const Icon(Icons.check_circle, color: Colors.green, size: 64),
          const SizedBox(height: 16),
          const Text(
            '🎉 Paiement complet !',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.green,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Tous les participants ont payé.\nLes commandes sont en cours de traitement.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () => context.go('/orders'),
            icon: const Icon(Icons.receipt_long),
            label: const Text('Voir mes commandes'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
