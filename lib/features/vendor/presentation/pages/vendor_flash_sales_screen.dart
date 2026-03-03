import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/navigation_helper.dart';

/// Écran de gestion des ventes flash pour les vendeurs
class VendorFlashSalesScreen extends StatefulWidget {
  const VendorFlashSalesScreen({super.key});

  @override
  State<VendorFlashSalesScreen> createState() => _VendorFlashSalesScreenState();
}

class _VendorFlashSalesScreenState extends State<VendorFlashSalesScreen> {
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _flashSales = [];
  List<Map<String, dynamic>> _products = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return;

      // Charger les ventes flash du vendeur
      final flashSales = await _supabase
          .from('flash_sales')
          .select('*, products(name, image_urls, price)')
          .eq('vendor_id', userId)
          .order('created_at', ascending: false);

      // Charger les produits du vendeur pour le formulaire
      final products = await _supabase
          .from('products')
          .select('id, name, price, image_urls, stock_quantity')
          .eq('vendor_id', userId)
          .eq('is_available', true);

      setState(() {
        _flashSales = List<Map<String, dynamic>>.from(flashSales);
        _products = List<Map<String, dynamic>>.from(products);
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showCreateFlashSaleDialog() {
    if (_products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vous devez d\'abord créer des produits')),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => CreateFlashSaleDialog(
        products: _products,
        onCreated: _loadData,
      ),
    );
  }

  Future<void> _cancelFlashSale(String flashSaleId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Annuler la vente flash'),
        content: const Text('Voulez-vous vraiment annuler cette vente flash ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Non'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Oui, annuler'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _supabase
          .from('flash_sales')
          .update({'status': 'cancelled'})
          .eq('id', flashSaleId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Vente flash annulée')),
        );
        _loadData();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'scheduled':
        return Colors.blue;
      case 'active':
        return Colors.green;
      case 'ended':
        return Colors.grey;
      case 'sold_out':
        return Colors.orange;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'scheduled':
        return 'Programmée';
      case 'active':
        return 'En cours';
      case 'ended':
        return 'Terminée';
      case 'sold_out':
        return 'Épuisée';
      case 'cancelled':
        return 'Annulée';
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => NavigationHelper.goBack(context, vendorFallback: '/vendor/dashboard'),
        ),
        title: const Text('Mes Ventes Flash'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _flashSales.isEmpty
              ? _buildEmptyState()
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _flashSales.length,
                    itemBuilder: (context, index) {
                      return _buildFlashSaleCard(_flashSales[index]);
                    },
                  ),
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateFlashSaleDialog,
        backgroundColor: AppTheme.primaryColor,
        icon: const Icon(Icons.flash_on, color: Colors.white),
        label: const Text('Créer', style: TextStyle(color: Colors.white)),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.flash_off, size: 80, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          const Text(
            'Aucune vente flash',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Créez votre première vente flash\npour booster vos ventes !',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _showCreateFlashSaleDialog,
            icon: const Icon(Icons.flash_on),
            label: const Text('Créer une vente flash'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFlashSaleCard(Map<String, dynamic> flashSale) {
    final product = flashSale['products'] as Map<String, dynamic>?;
    final status = flashSale['status'] ?? 'scheduled';
    final startsAt = DateTime.parse(flashSale['starts_at']);
    final endsAt = DateTime.parse(flashSale['ends_at']);
    final originalPrice = (flashSale['original_price'] as num).toDouble();
    final flashPrice = (flashSale['flash_price'] as num).toDouble();
    final discountPercent = ((originalPrice - flashPrice) / originalPrice * 100).round();
    final soldCount = flashSale['sold_count'] ?? 0;
    final totalStock = flashSale['total_stock'] ?? 0;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header avec statut
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: _getStatusColor(status).withOpacity(0.1),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(Icons.flash_on, color: _getStatusColor(status), size: 20),
                    const SizedBox(width: 8),
                    Text(
                      _getStatusText(status),
                      style: TextStyle(
                        color: _getStatusColor(status),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                if (status == 'scheduled' || status == 'active')
                  IconButton(
                    icon: const Icon(Icons.cancel, color: Colors.red),
                    onPressed: () => _cancelFlashSale(flashSale['id']),
                    tooltip: 'Annuler',
                  ),
              ],
            ),
          ),

          // Contenu
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Image produit
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 80,
                    height: 80,
                    color: Colors.grey.shade200,
                    child: product != null && product['image_urls'] != null
                        ? Image.network(
                            (product['image_urls'] as List).isNotEmpty
                                ? product['image_urls'][0]
                                : '',
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                const Icon(Icons.image, size: 40),
                          )
                        : const Icon(Icons.image, size: 40),
                  ),
                ),
                const SizedBox(width: 16),

                // Infos
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product?['name'] ?? 'Produit',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Text(
                            '${flashPrice.toStringAsFixed(0)} F',
                            style: const TextStyle(
                              color: Colors.red,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${originalPrice.toStringAsFixed(0)} F',
                            style: TextStyle(
                              color: Colors.grey.shade500,
                              decoration: TextDecoration.lineThrough,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '-$discountPercent%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Footer avec stats
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Stock
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Vendus: $soldCount / $totalStock',
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      width: 100,
                      child: LinearProgressIndicator(
                        value: totalStock > 0 ? soldCount / totalStock : 0,
                        backgroundColor: Colors.grey.shade300,
                        valueColor: AlwaysStoppedAnimation(
                          soldCount >= totalStock ? Colors.red : Colors.green,
                        ),
                      ),
                    ),
                  ],
                ),

                // Dates
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Début: ${DateFormat('dd/MM HH:mm').format(startsAt)}',
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                    ),
                    Text(
                      'Fin: ${DateFormat('dd/MM HH:mm').format(endsAt)}',
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Dialog pour créer une nouvelle vente flash
class CreateFlashSaleDialog extends StatefulWidget {
  final List<Map<String, dynamic>> products;
  final VoidCallback onCreated;

  const CreateFlashSaleDialog({
    super.key,
    required this.products,
    required this.onCreated,
  });

  @override
  State<CreateFlashSaleDialog> createState() => _CreateFlashSaleDialogState();
}

class _CreateFlashSaleDialogState extends State<CreateFlashSaleDialog> {
  final _supabase = Supabase.instance.client;
  final _formKey = GlobalKey<FormState>();
  
  Map<String, dynamic>? _selectedProduct;
  final _flashPriceController = TextEditingController();
  final _stockController = TextEditingController(text: '10');
  final _maxPerUserController = TextEditingController(text: '1');
  final _durationController = TextEditingController(text: '24');
  
  bool _isInstant = true; // Par défaut: vente instantanée
  DateTime _startDate = DateTime.now().add(const Duration(hours: 1));
  DateTime _endDate = DateTime.now().add(const Duration(hours: 25));
  
  bool _isLoading = false;

  @override
  void dispose() {
    _flashPriceController.dispose();
    _stockController.dispose();
    _maxPerUserController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  Future<void> _selectDateTime(bool isStart) async {
    final date = await showDatePicker(
      context: context,
      initialDate: isStart ? _startDate : _endDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );

    if (date == null) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(isStart ? _startDate : _endDate),
    );

    if (time == null) return;

    final dateTime = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );

    setState(() {
      if (isStart) {
        _startDate = dateTime;
        // Ajuster la fin si nécessaire
        if (_endDate.isBefore(_startDate.add(const Duration(hours: 1)))) {
          _endDate = _startDate.add(const Duration(hours: 24));
        }
      } else {
        _endDate = dateTime;
      }
    });
  }

  Future<void> _createFlashSale() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedProduct == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Veuillez sélectionner un produit')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('Non authentifié');

      final originalPrice = (_selectedProduct!['price'] as num).toDouble();
      final flashPrice = double.parse(_flashPriceController.text);

      if (flashPrice >= originalPrice) {
        throw Exception('Le prix flash doit être inférieur au prix original');
      }

      // Calculer les dates selon le mode
      final DateTime startAt;
      final DateTime endAt;
      
      if (_isInstant) {
        // Vente instantanée: commence maintenant
        startAt = DateTime.now();
        final durationHours = int.tryParse(_durationController.text) ?? 24;
        endAt = startAt.add(Duration(hours: durationHours));
      } else {
        // Vente programmée
        startAt = _startDate;
        endAt = _endDate;
      }

      await _supabase.from('flash_sales').insert({
        'product_id': _selectedProduct!['id'],
        'vendor_id': userId,
        'original_price': originalPrice,
        'flash_price': flashPrice,
        'total_stock': int.parse(_stockController.text),
        'max_per_user': int.parse(_maxPerUserController.text),
        'starts_at': startAt.toIso8601String(),
        'ends_at': endAt.toIso8601String(),
        'status': _isInstant ? 'active' : 'scheduled',
      });

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Vente flash créée avec succès !'),
            backgroundColor: Colors.green,
          ),
        );
        widget.onCreated();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            // Handle
            Container(
              margin: const EdgeInsets.symmetric(vertical: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            // Titre
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade100,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.flash_on, color: Colors.orange),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Créer une Vente Flash',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),

            const Divider(),

            // Formulaire
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Sélection du produit
                  const Text(
                    'Produit',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<Map<String, dynamic>>(
                    value: _selectedProduct,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      hintText: 'Sélectionner un produit',
                    ),
                    items: widget.products.map((product) {
                      return DropdownMenuItem(
                        value: product,
                        child: Text(
                          '${product['name']} - ${product['price']} F',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (value) {
                      setState(() {
                        _selectedProduct = value;
                        if (value != null) {
                          // Suggérer un prix flash (20% de réduction)
                          final price = (value['price'] as num).toDouble();
                          _flashPriceController.text = (price * 0.8).toStringAsFixed(0);
                        }
                      });
                    },
                    validator: (value) => value == null ? 'Requis' : null,
                  ),

                  if (_selectedProduct != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Prix original: ${_selectedProduct!['price']} FCFA',
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  ],

                  const SizedBox(height: 16),

                  // Prix flash
                  const Text(
                    'Prix Flash (FCFA)',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _flashPriceController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      prefixIcon: const Icon(Icons.sell),
                      suffixText: 'FCFA',
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) return 'Requis';
                      final price = double.tryParse(value);
                      if (price == null || price <= 0) return 'Prix invalide';
                      return null;
                    },
                  ),

                  const SizedBox(height: 16),

                  // Stock et max par user
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Stock disponible',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _stockController,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                prefixIcon: const Icon(Icons.inventory),
                              ),
                              validator: (value) {
                                if (value == null || value.isEmpty) return 'Requis';
                                final stock = int.tryParse(value);
                                if (stock == null || stock <= 0) return 'Invalide';
                                return null;
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Max / personne',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _maxPerUserController,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                prefixIcon: const Icon(Icons.person),
                              ),
                              validator: (value) {
                                if (value == null || value.isEmpty) return 'Requis';
                                final max = int.tryParse(value);
                                if (max == null || max <= 0) return 'Invalide';
                                return null;
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),

                  // Type de vente flash
                  const Text(
                    'Type de vente',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 12),

                  // Choix instantané ou programmé
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _isInstant = true),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: _isInstant ? Colors.orange.shade50 : Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _isInstant ? Colors.orange : Colors.grey.shade300,
                                width: 2,
                              ),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.flash_on,
                                  color: _isInstant ? Colors.orange : Colors.grey,
                                  size: 32,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Instantanée',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: _isInstant ? Colors.orange : Colors.grey,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Démarre maintenant',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: _isInstant ? Colors.orange.shade700 : Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _isInstant = false),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: !_isInstant ? Colors.blue.shade50 : Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: !_isInstant ? Colors.blue : Colors.grey.shade300,
                                width: 2,
                              ),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.schedule,
                                  color: !_isInstant ? Colors.blue : Colors.grey,
                                  size: 32,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Programmée',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: !_isInstant ? Colors.blue : Colors.grey,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Choisir la date',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: !_isInstant ? Colors.blue.shade700 : Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // Section selon le type choisi
                  if (_isInstant) ...[
                    // Durée pour vente instantanée
                    const Text(
                      'Durée de la vente (heures)',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _durationController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        prefixIcon: const Icon(Icons.timer),
                        suffixText: 'heures',
                        hintText: 'Ex: 24 pour 24h',
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) return 'Requis';
                        final hours = int.tryParse(value);
                        if (hours == null || hours <= 0) return 'Durée invalide';
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.flash_on, color: Colors.orange.shade700),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'La vente démarrera immédiatement après création !',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.orange.shade700,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    // Dates pour vente programmée
                    const Text(
                      'Période de la vente',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),

                    // Date de début
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.green.shade100,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.play_arrow, color: Colors.green),
                      ),
                      title: const Text('Début'),
                      subtitle: Text(
                        DateFormat('dd/MM/yyyy à HH:mm').format(_startDate),
                      ),
                      trailing: const Icon(Icons.edit),
                      onTap: () => _selectDateTime(true),
                    ),

                    // Date de fin
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.red.shade100,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.stop, color: Colors.red),
                      ),
                      title: const Text('Fin'),
                      subtitle: Text(
                        DateFormat('dd/MM/yyyy à HH:mm').format(_endDate),
                      ),
                      trailing: const Icon(Icons.edit),
                      onTap: () => _selectDateTime(false),
                    ),
                  ],

                  const SizedBox(height: 16),

                  // Info
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline, color: Colors.blue.shade700),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'La vente flash sera visible par tous les acheteurs pendant la période définie.',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.blue.shade700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Bouton de création
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.grey.shade200,
                    blurRadius: 10,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _createFlashSale,
                  icon: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.flash_on),
                  label: Text(_isLoading ? 'Création...' : 'Créer la vente flash'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
