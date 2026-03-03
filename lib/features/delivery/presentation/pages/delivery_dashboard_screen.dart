import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../../core/utils/error_handler.dart';
import '../../../../core/services/delivery_verification_service.dart';
import '../../../../core/services/chat_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../shared/presentation/pages/in_app_navigation_screen.dart';
import '../../../shared/presentation/pages/chat_screen.dart';

class DeliveryDashboardScreen extends StatefulWidget {
  final bool showBottomNav;

  const DeliveryDashboardScreen({super.key, this.showBottomNav = true});

  @override
  State<DeliveryDashboardScreen> createState() =>
      _DeliveryDashboardScreenState();
}

class _DeliveryDashboardScreenState extends State<DeliveryDashboardScreen> {
  final _supabase = Supabase.instance.client;
  bool _isAvailable = false;
  Map<String, dynamic>? _deliveryPerson;
  List<Map<String, dynamic>> _availableDeliveries = [];
  Map<String, dynamic>? _activeDelivery;
  bool _isLoading = true;
  double _todayEarnings = 0;
  int _completedToday = 0;

  @override
  void initState() {
    super.initState();
    _checkStatusAndLoad();
    _setupRealtimeListener();
  }

  /// Vérifie le statut du livreur avant de charger les données
  Future<void> _checkStatusAndLoad() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        if (mounted) context.go('/login');
        return;
      }

      // Vérifier le statut du livreur
      final profile = await _supabase
          .from('delivery_persons')
          .select('status')
          .eq('user_id', user.id)
          .maybeSingle();

      if (profile == null) {
        // Pas de profil livreur, rediriger vers l'inscription
        if (mounted) context.go('/delivery/setup');
        return;
      }

      final status = profile['status'];

      if (status == 'pending') {
        // Compte en attente de validation
        if (mounted) context.go('/delivery/pending');
        return;
      } else if (status == 'suspended' || status == 'rejected') {
        // Compte suspendu ou rejeté
        if (mounted) context.go('/delivery/pending');
        return;
      }

      // Compte actif, charger les données
      _loadData();
    } catch (e) {
      debugPrint('Error checking status: $e');
      if (mounted) context.go('/delivery/pending');
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      // Charger le profil livreur
      final profile = await _supabase
          .from('delivery_persons')
          .select()
          .eq('user_id', user.id)
          .single();

      // Double vérification du statut (au cas où)
      if (profile['status'] != 'active') {
        if (mounted) context.go('/delivery/pending');
        return;
      }

      _deliveryPerson = profile;
      _isAvailable = profile['is_available'] ?? false;

      // Charger la livraison active
      // Utiliser une jointure non-stricte pour éviter que la requête échoue
      try {
        final activeDelivery = await _supabase
            .from('delivery_assignments')
            .select('''
              *,
              orders (
                id, total_amount, delivery_address, delivery_fee, shop_id,
                delivery_latitude, delivery_longitude, customer_name, customer_phone,
                user_id, vendor_id,
                shops (id, name, address, latitude, longitude, user_id),
                order_items (id, quantity, unit_price, products (id, name))
              )
            ''')
            .eq('delivery_person_id', profile['id'])
            .inFilter('status', ['assigned', 'picked_up'])
            .order('assigned_at', ascending: false)
            .limit(1)
            .maybeSingle();

        // Ne pas écraser _activeDelivery s'il existe déjà et qu'on ne trouve rien
        // (cas où la DB n'a pas encore synchronisé après acceptation)
        if (activeDelivery != null) {
          _activeDelivery = activeDelivery;
        }

        debugPrint(
          '🚚 Livraison active trouvée: ${_activeDelivery != null ? _activeDelivery!['id'] : 'aucune'}',
        );

        if (_activeDelivery != null) {
          debugPrint(
            '   Status: ${_activeDelivery!['status']}, Order: ${_activeDelivery!['orders']?['id']}',
          );
        }
      } catch (e) {
        debugPrint('❌ Erreur chargement livraison active: $e');
        // Ne pas écraser _activeDelivery en cas d'erreur
      }

      // Charger les livraisons disponibles (en attente et non assignées)
      // IMPORTANT: Uniquement les commandes avec delivery_mode = 'aldi_delivery'
      // (pas les retraits en boutique ni les livraisons par le vendeur)
      if (_activeDelivery == null) {
        try {
          // Requête pour récupérer les assignments avec leurs commandes
          final availableDeliveries = await _supabase
              .from('delivery_assignments')
              .select('*, orders(*)')
              .eq('status', 'pending')
              .isFilter('delivery_person_id', null)
              .limit(50);

          // Filtrer uniquement les commandes avec delivery_mode = 'aldi_delivery'
          final aldiDeliveries = List<Map<String, dynamic>>.from(
            availableDeliveries,
          ).where((delivery) {
            final order = delivery['orders'];
            if (order == null) return false;
            final deliveryMode = order['delivery_mode'];
            // N'afficher que les commandes destinées aux livreurs ALDI
            return deliveryMode == 'aldi_delivery' || deliveryMode == 'yiika_delivery';
          }).toList();

          _availableDeliveries = aldiDeliveries;
          debugPrint(
            '📦 ${_availableDeliveries.length} livraisons ALDI disponibles (sur ${availableDeliveries.length} total)',
          );

          // Debug: afficher les détails
          for (var d in _availableDeliveries) {
            final order = d['orders'];
            debugPrint(
              '  - Assignment: ${d['id']}, Order: ${order?['id']}, Mode: ${order?['delivery_mode']}, Address: ${order?['delivery_address']}',
            );
          }
        } catch (e) {
          debugPrint('❌ Erreur chargement livraisons disponibles: $e');
          _availableDeliveries = [];
        }
      }

      // Calculer les gains du jour
      final today = DateTime.now();
      final startOfDay = DateTime(today.year, today.month, today.day);

      try {
        final todayDeliveries = await _supabase
            .from('delivery_assignments')
            .select('delivery_fee')
            .eq('delivery_person_id', profile['id'])
            .eq('status', 'delivered')
            .gte('delivered_at', startOfDay.toIso8601String());

        double earnings = 0;
        for (final d in todayDeliveries) {
          earnings += (d['delivery_fee'] ?? 0) * 0.8; // 80% pour le livreur
        }

        _todayEarnings = earnings;
        _completedToday = todayDeliveries.length;
      } catch (e) {
        debugPrint('❌ Erreur calcul gains: $e');
        _todayEarnings = 0;
        _completedToday = 0;
      }
    } catch (e) {
      debugPrint('❌ Error loading data: $e');
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    }

    setState(() => _isLoading = false);
  }

  void _setupRealtimeListener() {
    _supabase
        .channel('delivery_updates')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'delivery_assignments',
          callback: (payload) => _loadData(),
        )
        .subscribe();
  }

  Future<void> _toggleAvailability() async {
    if (_deliveryPerson == null) return;

    try {
      await _supabase
          .from('delivery_persons')
          .update({'is_available': !_isAvailable})
          .eq('id', _deliveryPerson!['id']);

      setState(() => _isAvailable = !_isAvailable);

      if (_isAvailable) {
        _loadData();
      }
    } catch (e) {
      ErrorHandler.showError(context, e);
    }
  }

  Future<void> _acceptDelivery(Map<String, dynamic> delivery) async {
    if (_deliveryPerson == null) {
      debugPrint('❌ _deliveryPerson est null!');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Erreur: Profil livreur non chargé. Rechargez la page.',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    try {
      debugPrint('🎯 Acceptation de la livraison: ${delivery['id']}');
      debugPrint('   delivery_person_id: ${_deliveryPerson!['id']}');
      debugPrint('   user_id actuel: ${_supabase.auth.currentUser?.id}');

      bool success = false;
      String? errorMsg;

      // Essayer d'abord avec la fonction RPC
      try {
        final result = await _supabase.rpc(
          'accept_delivery',
          params: {'p_assignment_id': delivery['id']},
        );

        debugPrint('📊 Résultat RPC accept_delivery: $result');

        // Gérer différents formats de réponse
        if (result is Map) {
          success = result['success'] == true;
          if (!success) {
            errorMsg = result['error']?.toString() ?? 'Erreur inconnue';
          }
        } else if (result == true) {
          success = true;
        } else {
          errorMsg = 'Réponse inattendue de la fonction RPC';
        }
      } catch (rpcError) {
        debugPrint('⚠️ Erreur RPC accept_delivery: $rpcError');

        // Fallback: essayer avec accept_delivery_assignment
        try {
          final result2 = await _supabase.rpc(
            'accept_delivery_assignment',
            params: {'p_assignment_id': delivery['id']},
          );
          debugPrint('📊 Résultat RPC accept_delivery_assignment: $result2');

          if (result2 is Map) {
            success = result2['success'] == true;
            if (!success) {
              errorMsg = result2['error']?.toString();
            }
          } else if (result2 == true) {
            success = true;
          }
        } catch (rpcError2) {
          debugPrint('⚠️ Erreur RPC accept_delivery_assignment: $rpcError2');

          // Dernier fallback: update direct
          try {
            debugPrint('🔄 Tentative d\'update direct...');
            await _supabase
                .from('delivery_assignments')
                .update({
                  'delivery_person_id': _deliveryPerson!['id'],
                  'status': 'assigned',
                  'assigned_at': DateTime.now().toIso8601String(),
                })
                .eq('id', delivery['id'])
                .eq('status', 'pending')
                .isFilter('delivery_person_id', null);

            success = true;
            debugPrint('✅ Update direct réussi!');
          } catch (updateError) {
            debugPrint('❌ Erreur update direct: $updateError');
            errorMsg = updateError.toString();
          }
        }
      }

      if (!success) {
        throw Exception(errorMsg ?? 'Erreur lors de l\'acceptation');
      }

      debugPrint('✅ Livraison acceptée!');

      // Mettre à jour immédiatement l'état local pour une meilleure UX
      setState(() {
        delivery['status'] = 'assigned';
        delivery['delivery_person_id'] = _deliveryPerson!['id'];
        delivery['assigned_at'] = DateTime.now().toIso8601String();
        _activeDelivery = delivery;
        _availableDeliveries.removeWhere((d) => d['id'] == delivery['id']);
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Livraison acceptée! Rendez-vous chez le vendeur.'),
            backgroundColor: Colors.green,
          ),
        );
      }

      // Recharger les données après un court délai
      await Future.delayed(const Duration(milliseconds: 500));
      if (mounted) {
        _loadData();
      }
    } catch (e) {
      debugPrint('❌ Erreur acceptation: $e');
      debugPrint('❌ Stack trace: ${StackTrace.current}');
      if (mounted) {
        String errorMsg = e.toString();
        // Nettoyer le message d'erreur
        errorMsg = errorMsg.replaceAll('Exception: ', '');

        if (errorMsg.contains('duplicate')) {
          errorMsg = 'Déjà acceptée par un autre livreur';
        } else if (errorMsg.contains('Aucune ligne') ||
            errorMsg.contains('no rows')) {
          errorMsg = 'Livraison déjà prise ou expirée';
        } else if (errorMsg.contains('limite') ||
            errorMsg.contains('limit') ||
            errorMsg.contains('simultanées')) {
          // Cette erreur vient du trigger SQL - il faut le désactiver côté Supabase
          errorMsg =
              'Terminez vos livraisons en cours avant d\'en accepter une nouvelle';
        } else if (errorMsg.contains('permission') ||
            errorMsg.contains('RLS')) {
          errorMsg = 'Permission refusée - contactez le support';
        } else if (errorMsg.contains('function') &&
            errorMsg.contains('does not exist')) {
          errorMsg = 'Configuration serveur incomplète - contactez le support';
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $errorMsg'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

  Future<void> _updateDeliveryStatus(String newStatus) async {
    if (_activeDelivery == null) return;

    try {
      final updateData = <String, dynamic>{'status': newStatus};

      if (newStatus == 'picked_up') {
        updateData['picked_up_at'] = DateTime.now().toIso8601String();
      } else if (newStatus == 'delivered') {
        updateData['delivered_at'] = DateTime.now().toIso8601String();
      }

      await _supabase
          .from('delivery_assignments')
          .update(updateData)
          .eq('id', _activeDelivery!['id']);

      // Mettre à jour aussi le statut de la commande
      final orderId =
          _activeDelivery!['order_id'] ?? _activeDelivery!['orders']?['id'];
      if (orderId != null) {
        String orderStatus = newStatus;
        if (newStatus == 'picked_up') {
          orderStatus = 'in_transit'; // La commande est en cours de livraison
        }
        await _supabase
            .from('orders')
            .update({'status': orderStatus})
            .eq('id', orderId);
      }

      // Mettre à jour immédiatement l'état local pour une meilleure UX
      setState(() {
        _activeDelivery!['status'] = newStatus;
        if (newStatus == 'picked_up') {
          _activeDelivery!['picked_up_at'] = DateTime.now().toIso8601String();
        } else if (newStatus == 'delivered') {
          _activeDelivery!['delivered_at'] = DateTime.now().toIso8601String();
          // La livraison est terminée, réinitialiser
          _activeDelivery = null;
        }
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              newStatus == 'picked_up'
                  ? 'Colis récupéré! Direction le client 🚗'
                  : 'Livraison terminée! Bien joué 🎉',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }

      // Recharger les données en arrière-plan
      _loadData();
    } catch (e) {
      ErrorHandler.showError(context, e);
    }
  }

  /// Scanner le QR code du vendeur pour confirmer la récupération du colis
  Future<void> _scanVendorQRCode() async {
    if (_activeDelivery == null) return;

    final assignmentId = _activeDelivery!['id'] as String;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _VendorQRScannerSheet(
        assignmentId: assignmentId,
        onSuccess: () {
          // Mettre à jour l'état local immédiatement
          setState(() {
            _activeDelivery!['status'] = 'picked_up';
            _activeDelivery!['picked_up_at'] = DateTime.now().toIso8601String();
          });

          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✅ Colis récupéré ! Direction le client 🚗'),
              backgroundColor: Colors.green,
            ),
          );

          // Recharger en arrière-plan
          _loadData();
        },
        onManualCodeRequested: () => _showManualCodeDialog(),
      ),
    );
  }

  /// Dialog pour entrer le code manuellement si le scan ne fonctionne pas
  Future<void> _showManualCodeDialog() async {
    final codeController = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.tag, color: Colors.orange),
            SizedBox(width: 8),
            Text('Numéro de commande'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Entrez le numéro de commande (visible sur l\'écran du vendeur) :',
              style: TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: codeController,
              decoration: const InputDecoration(
                labelText: 'Numéro de commande',
                hintText: 'Ex: #A1B2C3D4',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.tag),
              ),
              textCapitalization: TextCapitalization.characters,
              autofocus: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (codeController.text.isEmpty) return;

              // Utiliser la méthode unifiée avec le numéro de commande
              final result =
                  await DeliveryVerificationService.verifyByOrderNumber(
                    orderNumber: codeController.text.trim(),
                    verifierId: _supabase.auth.currentUser!.id,
                    assignmentId: _activeDelivery!['id'],
                    role: 'deliverer',
                  );

              if (result['success'] == true) {
                if (mounted) Navigator.pop(context, true);
              } else {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(result['error'] ?? 'Code invalide'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            child: const Text('Vérifier'),
          ),
        ],
      ),
    );

    if (result == true) {
      setState(() {
        _activeDelivery!['status'] = 'picked_up';
        _activeDelivery!['picked_up_at'] = DateTime.now().toIso8601String();
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Colis récupéré ! Direction le client 🚗'),
            backgroundColor: Colors.green,
          ),
        );
      }

      _loadData();
    }
  }

  /// Afficher mon QR code pour que le client le scanne
  Future<void> _showMyDeliveryQRCode() async {
    if (_activeDelivery == null) return;

    final orderId =
        _activeDelivery!['order_id'] as String? ??
        _activeDelivery!['orders']?['id'] as String?;
    if (orderId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Erreur: Commande non trouvée'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // Utiliser le numéro de commande simplifié
    final orderNumber = orderId.length >= 8
        ? orderId.substring(0, 8).toUpperCase()
        : orderId.toUpperCase();

    final qrData = DeliveryVerificationService.generateSimpleQRData(orderId);

    if (!mounted) return;

    // Afficher le QR code avec le numéro de commande
    await showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.qr_code,
                    color: Colors.green,
                    size: 48,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Confirmation de livraison',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Le client doit scanner ce QR code\nou saisir le numéro de commande',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey[600], fontSize: 14),
                ),
                const SizedBox(height: 20),

                // QR Code
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.green, width: 3),
                  ),
                  child: QrImageView(
                    data: qrData['qrData'] as String,
                    version: QrVersions.auto,
                    size: 200,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: Colors.green,
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: Colors.black,
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // Numéro de commande (le code simple)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.blue[50],
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.blue[200]!),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'Numéro de commande',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '#$orderNumber',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 2,
                          color: Colors.blue[800],
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.info_outline,
                        color: Colors.orange,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Le client peut aussi saisir ce numéro\nmanuellement pour confirmer',
                          style: TextStyle(
                            color: Colors.orange[800],
                            fontSize: 12,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Fermer'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tableau de bord'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
          IconButton(
            icon: const Icon(Icons.person),
            onPressed: () => context.push('/delivery/profile'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Toggle disponibilité
              _buildAvailabilityCard(),

              const SizedBox(height: 16),

              // Stats du jour
              _buildStatsRow(),

              const SizedBox(height: 24),

              // Livraison active
              if (_activeDelivery != null) ...[
                const Text(
                  'Livraison en cours',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                _buildActiveDeliveryCard(),
                const SizedBox(height: 24),
              ],

              // Livraisons disponibles (afficher même si hors ligne pour info)
              if (_activeDelivery == null) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Livraisons disponibles (${_availableDeliveries.length})',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (!_isAvailable)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.orange[100],
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Hors ligne',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.orange[800],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),

                if (_availableDeliveries.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(40),
                      child: Column(
                        children: [
                          Icon(
                            Icons.local_shipping_outlined,
                            size: 64,
                            color: Colors.grey[400],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Pas de livraisons disponibles',
                            style: TextStyle(
                              fontSize: 16,
                              color: Colors.grey[600],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Nouvelles demandes bientôt!',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.grey[500],
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ..._availableDeliveries.map(
                    (d) => _buildDeliveryCard(d, canAccept: _isAvailable),
                  ),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: widget.showBottomNav
          ? Container(
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 10,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: SafeArea(
                child: BottomNavigationBar(
                  currentIndex: 0,
                  backgroundColor: Colors.white,
                  elevation: 0,
                  selectedItemColor: Colors.orange,
                  unselectedItemColor: Colors.grey,
                  type: BottomNavigationBarType.fixed,
                  onTap: (index) {
                    switch (index) {
                      case 0:
                        // Déjà sur le dashboard
                        break;
                      case 1:
                        context.push('/delivery/history');
                        break;
                      case 2:
                        context.push('/delivery/earnings');
                        break;
                    }
                  },
                  items: const [
                    BottomNavigationBarItem(
                      icon: Icon(Icons.dashboard),
                      label: 'Accueil',
                    ),
                    BottomNavigationBarItem(
                      icon: Icon(Icons.history),
                      label: 'Historique',
                    ),
                    BottomNavigationBarItem(
                      icon: Icon(Icons.account_balance_wallet),
                      label: 'Gains',
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildAvailabilityCard() {
    return Card(
      color: _isAvailable ? Colors.green[50] : Colors.grey[100],
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _isAvailable ? Colors.green : Colors.grey,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _isAvailable
                        ? 'Vous êtes en ligne'
                        : 'Vous êtes hors ligne',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  Text(
                    _isAvailable
                        ? 'Vous recevez les demandes de livraison'
                        : 'Activez pour recevoir des demandes',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ],
              ),
            ),
            Switch(
              value: _isAvailable,
              onChanged: (_) => _toggleAvailability(),
              activeThumbColor: Colors.green,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatsRow() {
    return Row(
      children: [
        Expanded(
          child: _buildStatCard(
            'Gains du jour',
            '${_todayEarnings.toStringAsFixed(0)} FCFA',
            Icons.account_balance_wallet,
            Colors.green,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildStatCard(
            'Livraisons',
            '$_completedToday aujourd\'hui',
            Icons.local_shipping,
            Colors.blue,
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              title,
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveDeliveryCard() {
    final order = _activeDelivery!['orders'] as Map<String, dynamic>?;
    final status = _activeDelivery!['status'];
    final fee = _activeDelivery!['delivery_fee'];
    final earnings = fee != null ? (fee * 0.8).toStringAsFixed(0) : '0';

    // Infos commande - utiliser order_number si disponible
    final orderId =
        order?['id']?.toString() ??
        _activeDelivery!['order_id']?.toString() ??
        '';

    // Priorité: order_number > génération à partir de l'ID
    // IMPORTANT: Utiliser les 8 premiers caractères pour cohérence avec client/vendeur
    String orderNumber;
    if (order?['order_number'] != null &&
        order!['order_number'].toString().isNotEmpty) {
      orderNumber = order['order_number'].toString();
    } else if (orderId.length >= 8) {
      // Utiliser les 8 premiers caractères de l'UUID (même format que client/vendeur)
      orderNumber = orderId.substring(0, 8).toUpperCase();
    } else {
      orderNumber = orderId.isNotEmpty ? orderId.toUpperCase() : 'N/A';
    }

    final customerName = order?['customer_name'] ?? 'Client';
    final customerPhone = order?['customer_phone'];
    final orderItems = order?['order_items'] as List<dynamic>? ?? [];
    final totalAmount = order?['total_amount'] ?? 0;

    // Gérer les cas où order ou shops peuvent être null
    final shops = order?['shops'] as Map<String, dynamic>?;
    final shopName =
        shops?['name'] ?? _activeDelivery!['pickup_address'] ?? 'Boutique';
    final shopAddress =
        shops?['address'] ??
        _activeDelivery!['pickup_address'] ??
        'Adresse non spécifiée';

    // Gérer delivery_address qui peut être String ou Map
    String deliveryAddress = 'Adresse non spécifiée';
    final rawAddress =
        _activeDelivery!['delivery_address'] ?? order?['delivery_address'];
    if (rawAddress is String && rawAddress.isNotEmpty) {
      deliveryAddress = rawAddress;
    } else if (rawAddress is Map) {
      deliveryAddress =
          rawAddress['address']?.toString() ?? 'Adresse non spécifiée';
    }

    return Card(
      color: Colors.orange[50],
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // En-tête avec numéro de commande et statut
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.orange,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    status == 'assigned' ? 'À récupérer' : 'En livraison',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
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
                    color: Colors.blue[100],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '#$orderNumber',
                    style: TextStyle(
                      color: Colors.blue[800],
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  '$earnings FCFA',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Détails de la commande
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey[300]!),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Montant total
                  Row(
                    children: [
                      Icon(
                        Icons.shopping_bag,
                        size: 16,
                        color: Colors.grey[600],
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Total: $totalAmount FCFA',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                  if (orderItems.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Divider(height: 1),
                    const SizedBox(height: 8),
                    // Liste des produits
                    Text(
                      'Articles (${orderItems.length}):',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    ...orderItems.take(3).map((item) {
                      final product = item['products'] as Map<String, dynamic>?;
                      final productName = product?['name'] ?? 'Produit';
                      final quantity = item['quantity'] ?? 1;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Row(
                          children: [
                            const Text('• ', style: TextStyle(fontSize: 12)),
                            Expanded(
                              child: Text(
                                '$productName x$quantity',
                                style: const TextStyle(fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    if (orderItems.length > 3)
                      Text(
                        '+ ${orderItems.length - 3} autre(s) article(s)',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey[500],
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Vendeur (point de récupération)
            _buildLocationRow(
              Icons.store,
              shopName,
              shopAddress,
              status == 'assigned',
            ),

            const Padding(
              padding: EdgeInsets.only(left: 11),
              child: Icon(Icons.more_vert, size: 20, color: Colors.grey),
            ),

            // Client (point de livraison)
            _buildLocationRow(
              Icons.location_on,
              customerName,
              deliveryAddress,
              status == 'picked_up',
            ),

            const SizedBox(height: 20),

            // Boutons d'action principaux
            _buildActionButtons(status, order, shops),
          ],
        ),
      ),
    );
  }

  /// Construit les boutons d'action avec une meilleure ergonomie
  Widget _buildActionButtons(
    String status,
    Map<String, dynamic>? order,
    Map<String, dynamic>? shops,
  ) {
    // Déterminer si on a les coordonnées de navigation
    bool canNavigate = false;
    double? destLat;
    double? destLng;
    String destName = 'Destination';
    String? destAddress;

    if (status == 'assigned') {
      // Coordonnées de la boutique - essayer plusieurs sources
      // 1. Depuis shops (jointure)
      destLat = shops?['latitude']?.toDouble();
      destLng = shops?['longitude']?.toDouble();
      destName = shops?['name'] ?? 'Boutique';
      destAddress = shops?['address'];

      // 2. Fallback: depuis delivery_assignments (pickup_latitude/longitude)
      if (destLat == null || destLng == null) {
        destLat = _activeDelivery?['pickup_latitude']?.toDouble();
        destLng = _activeDelivery?['pickup_longitude']?.toDouble();
        destAddress = _activeDelivery?['pickup_address'];
      }

      canNavigate = destLat != null && destLng != null;

      // Debug pour comprendre le problème
      debugPrint('🗺️ Navigation boutique: lat=$destLat, lng=$destLng');
      debugPrint('   shops=$shops');
      debugPrint(
        '   pickup_lat=${_activeDelivery?['pickup_latitude']}, pickup_lng=${_activeDelivery?['pickup_longitude']}',
      );
    } else {
      // Coordonnées du client
      destLat =
          _activeDelivery?['delivery_latitude']?.toDouble() ??
          order?['delivery_latitude']?.toDouble();
      destLng =
          _activeDelivery?['delivery_longitude']?.toDouble() ??
          order?['delivery_longitude']?.toDouble();
      destName = 'Client';

      // L'adresse peut être du texte ou du JSONB
      final deliveryAddress = order?['delivery_address'];
      if (deliveryAddress is Map) {
        destAddress = deliveryAddress['address']?.toString();
      } else if (deliveryAddress is String) {
        destAddress = deliveryAddress;
      }

      canNavigate = destLat != null && destLng != null;

      // Debug
      debugPrint('🗺️ Navigation client: lat=$destLat, lng=$destLng');
    }

    // Le scan n'apparaît que quand le livreur est sur place
    // - status 'assigned': le livreur doit aller chez le vendeur → scan QR du vendeur
    // - status 'picked_up': le livreur doit aller chez le client → afficher son QR

    return Column(
      children: [
        // === BOUTON NAVIGATION ===
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          child: ElevatedButton.icon(
            onPressed: canNavigate
                ? () => _openNavigationDirect(
                    destLat!,
                    destLng!,
                    destName,
                    destAddress,
                    order?['id'],
                    targetType: status == 'assigned' ? 'vendor' : 'customer',
                  )
                : null,
            icon: const Icon(Icons.navigation, size: 24),
            label: Text(
              status == 'assigned'
                  ? '🏪 Naviguer vers la boutique'
                  : '📍 Naviguer vers le client',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              foregroundColor: Colors.white,
              disabledBackgroundColor: Colors.grey[300],
              disabledForegroundColor: Colors.grey[600],
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),

        // Message si navigation indisponible
        if (!canNavigate)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orange[50],
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.orange[300]!),
            ),
            child: Row(
              children: [
                Icon(Icons.warning_amber, color: Colors.orange[700], size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    status == 'assigned'
                        ? 'Coordonnées de la boutique non disponibles. Contactez le vendeur pour l\'adresse.'
                        : 'Coordonnées du client non disponibles.',
                    style: TextStyle(fontSize: 12, color: Colors.orange[700]),
                  ),
                ),
              ],
            ),
          ),

        // === BOUTON SCAN/QR ===
        // Logique:
        // - status 'assigned': Bouton pour scanner le QR du vendeur (quand arrivé à la boutique)
        // - status 'picked_up': Bouton pour afficher son QR au client (quand arrivé chez le client)
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () {
              if (status == 'assigned') {
                _scanVendorQRCode();
              } else {
                _showMyDeliveryQRCode();
              }
            },
            icon: Icon(
              status == 'assigned' ? Icons.qr_code_scanner : Icons.qr_code,
              size: 24,
            ),
            label: Text(
              status == 'assigned'
                  ? '📷 Scanner QR du vendeur'
                  : '📱 Afficher mon QR au client',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),

        // Info contextuelle
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.blue[50],
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.blue[200]!),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: Colors.blue[700], size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    status == 'assigned'
                        ? 'Arrivé à la boutique ? Scannez le QR du vendeur pour confirmer la récupération du colis.'
                        : 'Arrivé chez le client ? Montrez votre QR code au client pour confirmer la livraison.',
                    style: TextStyle(fontSize: 12, color: Colors.blue[700]),
                  ),
                ),
              ],
            ),
          ),
        ),

        // === BOUTON CONTACTER ===
        const SizedBox(height: 12),
        _buildContactButton(status, order, shops),
      ],
    );
  }

  /// Bouton pour contacter le vendeur ou le client selon le statut
  Widget _buildContactButton(
    String status,
    Map<String, dynamic>? order,
    Map<String, dynamic>? shops,
  ) {
    // Déterminer qui contacter selon le statut
    // - status 'assigned': on va chez le vendeur → contacter le vendeur
    // - status 'picked_up': on va chez le client → contacter le client

    String? targetUserId;
    String targetName;
    String buttonLabel;
    IconData buttonIcon;

    if (status == 'assigned') {
      // Contacter le VENDEUR (propriétaire de la commande)
      // Le vendor_id est l'ID de l'utilisateur vendeur
      targetUserId = order?['vendor_id'] ?? shops?['user_id'];
      targetName = shops?['name'] ?? 'Vendeur';
      buttonLabel = '💬 Contacter le vendeur';
      buttonIcon = Icons.store;
    } else {
      // Contacter le CLIENT (qui a passé la commande)
      targetUserId = order?['user_id'];
      targetName = order?['customer_name'] ?? 'Client';
      buttonLabel = '💬 Contacter le client';
      buttonIcon = Icons.person;
    }

    final bool canContact = targetUserId != null && targetUserId.isNotEmpty;

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: canContact
            ? () => _contactUser(targetUserId!, targetName, order?['id'])
            : null,
        icon: Icon(buttonIcon, size: 20),
        label: Text(
          buttonLabel,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.blue[700],
          side: BorderSide(
            color: canContact ? Colors.blue[300]! : Colors.grey[300]!,
          ),
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  /// Ouvre une conversation avec l'utilisateur cible (vendeur ou client)
  Future<void> _contactUser(
    String targetUserId,
    String targetName,
    String? orderId,
  ) async {
    final currentUserId = _supabase.auth.currentUser?.id;
    if (currentUserId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vous devez être connecté pour envoyer un message'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // Vérifier qu'on ne se contacte pas soi-même
    if (currentUserId == targetUserId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vous ne pouvez pas vous contacter vous-même'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    try {
      // Créer ou récupérer la conversation
      final conversationId = await ChatService().getOrCreateConversation(
        userId1: currentUserId,
        userId2: targetUserId,
      );

      if (conversationId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossible de créer la conversation'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      // Ouvrir l'écran de chat
      if (!mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ChatScreen(
            conversationId: conversationId,
            otherUserId: targetUserId,
            otherUserName: targetName,
          ),
        ),
      );

      debugPrint(
        '💬 Conversation ouverte avec $targetName (ID: $targetUserId) pour commande $orderId',
      );
    } catch (e) {
      debugPrint('❌ Erreur ouverture conversation: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erreur: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  /// Ouvrir la navigation directement avec les coordonnées fournies
  void _openNavigationDirect(
    double lat,
    double lng,
    String name,
    String? address,
    String? orderId, {
    String targetType = 'vendor',
  }) {
    final assignmentId = _activeDelivery?['id'] as String?;
    final shopName = _activeDelivery?['orders']?['shops']?['name'] as String?;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => InAppNavigationScreen(
          destinationLat: lat,
          destinationLng: lng,
          destinationName: name,
          destinationAddress: address,
          orderId: orderId,
          assignmentId: assignmentId,
          userRole: 'delivery',
          targetType: targetType,
          shopName: shopName,
        ),
      ),
    );
  }

  Widget _buildLocationRow(
    IconData icon,
    String title,
    String address,
    bool isActive,
  ) {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isActive ? Colors.orange : Colors.grey[300],
          ),
          child: Icon(icon, size: 14, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                ),
              ),
              Text(
                address,
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDeliveryCard(
    Map<String, dynamic> delivery, {
    bool canAccept = true,
  }) {
    final order = delivery['orders'] as Map<String, dynamic>?;
    final fee = delivery['delivery_fee'] ?? 0;
    final myEarnings = (fee is num ? fee : 0) * 0.8;

    // Infos commande - utiliser order_number si disponible, sinon générer un numéro lisible
    final orderId =
        order?['id']?.toString() ?? delivery['order_id']?.toString() ?? '';

    // Priorité: order_number > génération à partir de l'ID
    // IMPORTANT: Utiliser les 8 premiers caractères pour cohérence avec client/vendeur
    String orderNumber;
    if (order?['order_number'] != null &&
        order!['order_number'].toString().isNotEmpty) {
      orderNumber = order['order_number'].toString();
    } else if (orderId.length >= 8) {
      // Utiliser les 8 premiers caractères de l'UUID (même format que client/vendeur)
      orderNumber = orderId.substring(0, 8).toUpperCase();
    } else {
      orderNumber = orderId.isNotEmpty ? orderId.toUpperCase() : 'N/A';
    }

    final customerName = order?['customer_name'] ?? 'Client';
    final orderItems = order?['order_items'] as List<dynamic>? ?? [];
    final totalAmount = order?['total_amount'] ?? 0;

    // Gérer delivery_address qui peut être String ou Map
    String deliveryAddress = 'Adresse non spécifiée';
    // Essayer d'abord depuis l'assignment
    final assignmentAddress = delivery['delivery_address'];
    if (assignmentAddress != null && assignmentAddress.toString().isNotEmpty) {
      deliveryAddress = assignmentAddress.toString();
    } else {
      // Sinon depuis la commande
      final rawAddress = order?['delivery_address'];
      if (rawAddress is String && rawAddress.isNotEmpty) {
        deliveryAddress = rawAddress;
      } else if (rawAddress is Map) {
        deliveryAddress =
            rawAddress['address']?.toString() ?? 'Adresse non spécifiée';
      }
    }

    // Nom de la boutique
    final shopName =
        order?['shops']?['name'] ?? delivery['pickup_address'] ?? 'Boutique';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // En-tête avec numéro de commande
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.blue[100],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '#$orderNumber',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: Colors.blue[800],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    shopName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${myEarnings.toStringAsFixed(0)} FCFA',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Détails de la commande
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.grey[50],
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Montant total
                  Row(
                    children: [
                      Icon(
                        Icons.shopping_bag,
                        size: 14,
                        color: Colors.grey[600],
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Total: $totalAmount FCFA',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  if (orderItems.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    // Liste des produits (max 2)
                    ...orderItems.take(2).map((item) {
                      final product = item['products'] as Map<String, dynamic>?;
                      final productName = product?['name'] ?? 'Produit';
                      final quantity = item['quantity'] ?? 1;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Row(
                          children: [
                            Text(
                              '• ',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey[600],
                              ),
                            ),
                            Expanded(
                              child: Text(
                                '$productName x$quantity',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey[700],
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    if (orderItems.length > 2)
                      Text(
                        '+ ${orderItems.length - 2} autre(s)',
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.grey[500],
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Client et adresse
            Row(
              children: [
                Icon(Icons.person, size: 14, color: Colors.grey[600]),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    customerName,
                    style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.location_on, size: 14, color: Colors.orange),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    deliveryAddress,
                    style: const TextStyle(fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: canAccept ? () => _acceptDelivery(delivery) : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: canAccept ? null : Colors.grey[300],
                ),
                child: Text(
                  canAccept ? 'Accepter' : 'Passez en ligne pour accepter',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Widget pour scanner le QR code du vendeur
class _VendorQRScannerSheet extends StatefulWidget {
  final String assignmentId;
  final VoidCallback onSuccess;
  final VoidCallback onManualCodeRequested;

  const _VendorQRScannerSheet({
    required this.assignmentId,
    required this.onSuccess,
    required this.onManualCodeRequested,
  });

  @override
  State<_VendorQRScannerSheet> createState() => _VendorQRScannerSheetState();
}

class _VendorQRScannerSheetState extends State<_VendorQRScannerSheet> {
  final MobileScannerController _scannerController = MobileScannerController();
  bool _isProcessing = false;
  bool _hasScanned = false;

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_isProcessing || _hasScanned) return;

    final List<Barcode> barcodes = capture.barcodes;
    if (barcodes.isEmpty) return;

    final String? code = barcodes.first.rawValue;
    if (code == null || code.isEmpty) return;

    setState(() {
      _isProcessing = true;
      _hasScanned = true;
    });

    try {
      // Parser le QR code pour obtenir le numéro de commande
      final orderNumber = DeliveryVerificationService.parseQRCode(code);

      if (orderNumber == null) {
        setState(() {
          _isProcessing = false;
          _hasScanned = false;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('QR code non reconnu. Essayez le mode manuel.'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      // Utiliser la méthode unifiée avec le numéro de commande
      final result = await DeliveryVerificationService.verifyByOrderNumber(
        orderNumber: orderNumber,
        verifierId: Supabase.instance.client.auth.currentUser!.id,
        assignmentId: widget.assignmentId,
        role: 'deliverer',
      );

      if (!mounted) return;

      if (result['success'] == true) {
        Navigator.pop(context);
        widget.onSuccess();
      } else {
        setState(() {
          _isProcessing = false;
          _hasScanned = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['error'] ?? 'Erreur de vérification'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _hasScanned = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Handle
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.qr_code_scanner,
                    color: Colors.orange,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Scanner le QR du vendeur',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Demandez au vendeur d\'afficher son QR code',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),

          // Scanner
          Expanded(
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: MobileScanner(
                    controller: _scannerController,
                    onDetect: _onDetect,
                  ),
                ),

                // Overlay
                Center(
                  child: Container(
                    width: 250,
                    height: 250,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.orange, width: 3),
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),

                // Loading
                if (_isProcessing)
                  Container(
                    color: Colors.black54,
                    child: const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(color: Colors.white),
                          SizedBox(height: 16),
                          Text(
                            'Vérification en cours...',
                            style: TextStyle(color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Actions
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Flashlight toggle
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      onPressed: () => _scannerController.toggleTorch(),
                      icon: const Icon(Icons.flashlight_on),
                      tooltip: 'Lampe torche',
                    ),
                    const SizedBox(width: 32),
                    IconButton(
                      onPressed: () => _scannerController.switchCamera(),
                      icon: const Icon(Icons.cameraswitch),
                      tooltip: 'Changer caméra',
                    ),
                  ],
                ),

                const SizedBox(height: 8),

                // Manual code button
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onManualCodeRequested();
                  },
                  icon: const Icon(Icons.keyboard),
                  label: const Text('Entrer le code manuellement'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
