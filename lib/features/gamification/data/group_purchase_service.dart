import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/services/supabase_service.dart';
import '../domain/group_purchase_model.dart';

class GroupPurchaseService {
  static final _client = SupabaseService.client;

  // Récupérer tous les achats groupés ouverts
  static Future<List<GroupPurchaseModel>> getOpenGroupPurchases() async {
    try {
      final now = DateTime.now().toIso8601String();

      final response = await _client
          .from('group_purchases')
          .select('*, products(*), group_purchase_participants(*)')
          .eq('status', 'open')
          .gte('expires_at', now)
          .order('expires_at', ascending: true);

      debugPrint('📦 Achats groupés ouverts: ${(response as List).length}');

      return (response)
          .map((json) => GroupPurchaseModel.fromJson(json))
          .toList();
    } catch (e) {
      debugPrint('❌ Erreur chargement achats groupés: $e');
      return [];
    }
  }

  // Récupérer un achat groupé par ID
  static Future<GroupPurchaseModel?> getGroupPurchaseById(String id) async {
    final response = await _client
        .from('group_purchases')
        .select('*, products(*), group_purchase_participants(*)')
        .eq('id', id)
        .maybeSingle();

    if (response == null) return null;
    return GroupPurchaseModel.fromJson(response);
  }

  // Récupérer un achat groupé par code de partage
  static Future<GroupPurchaseModel?> getGroupPurchaseByCode(
    String shareCode,
  ) async {
    final response = await _client
        .from('group_purchases')
        .select('*, products(*), group_purchase_participants(*)')
        .eq('share_code', shareCode.toUpperCase())
        .maybeSingle();

    if (response == null) return null;
    return GroupPurchaseModel.fromJson(response);
  }

  // Créer un achat groupé
  static Future<Map<String, dynamic>> createGroupPurchase({
    required String productId,
    required String vendorId,
    required double originalPrice,
    required double groupPrice2,
    double? groupPrice3,
    double? groupPrice5,
    double? groupPrice10,
    required int durationHours,
    String? title,
    String? description,
    int minParticipants = 2,
    int? maxParticipants,
    bool autoAccept = false,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return {'success': false, 'error': 'Utilisateur non connecté'};
    }

    try {
      final expiresAt = DateTime.now().add(Duration(hours: durationHours));

      final response = await _client
          .from('group_purchases')
          .insert({
            'product_id': productId,
            'vendor_id': vendorId,
            'creator_id': userId,
            'original_price': originalPrice,
            'group_price_2': groupPrice2,
            'group_price_3': groupPrice3,
            'group_price_5': groupPrice5,
            'group_price_10': groupPrice10,
            'min_participants': minParticipants,
            'max_participants': maxParticipants,
            'expires_at': expiresAt.toIso8601String(),
            'title': title,
            'description': description,
            'auto_accepted': autoAccept,
          })
          .select()
          .single();

      final groupPurchase = GroupPurchaseModel.fromJson(response);

      // Ajouter automatiquement le créateur comme premier participant
      await _client.from('group_purchase_participants').insert({
        'group_purchase_id': groupPurchase.id,
        'user_id': userId,
      });

      final fullGroup = await getGroupPurchaseById(groupPurchase.id);
      return {'success': true, 'group': fullGroup};
    } catch (e) {
      debugPrint('❌ Erreur création achat groupé: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  // Rejoindre un achat groupé
  static Future<Map<String, dynamic>> joinGroupPurchase(
    String groupPurchaseId,
  ) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return {'success': false, 'message': 'Utilisateur non connecté'};
    }

    try {
      final groupPurchase = await getGroupPurchaseById(groupPurchaseId);
      if (groupPurchase == null) {
        return {'success': false, 'message': 'Achat groupé introuvable'};
      }

      if (!groupPurchase.canJoin) {
        if (groupPurchase.isExpired) {
          return {'success': false, 'message': 'Cet achat groupé a expiré'};
        }
        if (!groupPurchase.isOpen) {
          return {
            'success': false,
            'message': 'Cet achat groupé n\'est plus ouvert',
          };
        }
        return {
          'success': false,
          'message': 'Nombre maximum de participants atteint',
        };
      }

      // Vérifier si déjà participant
      final existingParticipant = await _client
          .from('group_purchase_participants')
          .select()
          .eq('group_purchase_id', groupPurchaseId)
          .eq('user_id', userId)
          .maybeSingle();

      if (existingParticipant != null) {
        return {
          'success': false,
          'message': 'Vous participez déjà à cet achat groupé',
        };
      }

      // Rejoindre le groupe
      await _client.from('group_purchase_participants').insert({
        'group_purchase_id': groupPurchaseId,
        'user_id': userId,
      });

      // Récupérer le groupe mis à jour
      final updatedGroup = await getGroupPurchaseById(groupPurchaseId);

      // Vérifier si le minimum est atteint
      if (updatedGroup != null &&
          updatedGroup.hasReachedMinimum &&
          updatedGroup.isOpen) {
        // Si auto_accepted est true, le groupe passe directement en 'success'
        // Sinon, il passe en 'pending' en attente d'acceptation par le vendeur
        final newStatus = updatedGroup.autoAccepted ? 'success' : 'pending';
        await _client
            .from('group_purchases')
            .update({'status': newStatus})
            .eq('id', groupPurchaseId);

        debugPrint(
          '📦 Groupe ${groupPurchaseId} - Minimum atteint, nouveau statut: $newStatus (autoAccepted: ${updatedGroup.autoAccepted})',
        );
      }

      return {
        'success': true,
        'message': 'Vous avez rejoint l\'achat groupé !',
        'group_purchase': updatedGroup,
      };
    } catch (e) {
      if (e.toString().contains('duplicate')) {
        return {
          'success': false,
          'message': 'Vous participez déjà à cet achat groupé',
        };
      }
      return {'success': false, 'message': 'Erreur: ${e.toString()}'};
    }
  }

  // Quitter un achat groupé
  static Future<bool> leaveGroupPurchase(String groupPurchaseId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return false;

    try {
      // Vérifier qu'on n'est pas le créateur
      final groupPurchase = await getGroupPurchaseById(groupPurchaseId);
      if (groupPurchase?.creatorId == userId) {
        return false; // Le créateur ne peut pas quitter
      }

      await _client
          .from('group_purchase_participants')
          .delete()
          .eq('group_purchase_id', groupPurchaseId)
          .eq('user_id', userId);

      return true;
    } catch (e) {
      return false;
    }
  }

  // Récupérer les achats groupés d'un utilisateur
  static Future<List<GroupPurchaseModel>> getUserGroupPurchases() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];

    try {
      // Récupérer les IDs des groupes où l'utilisateur participe
      final participations = await _client
          .from('group_purchase_participants')
          .select('group_purchase_id')
          .eq('user_id', userId);

      final groupIds = (participations as List)
          .map((p) => p['group_purchase_id'] as String)
          .toList();

      if (groupIds.isEmpty) return [];

      final response = await _client
          .from('group_purchases')
          .select('*, products(*), group_purchase_participants(*)')
          .inFilter('id', groupIds)
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => GroupPurchaseModel.fromJson(json))
          .toList();
    } catch (e) {
      return [];
    }
  }

  // Récupérer les achats groupés créés par l'utilisateur
  static Future<List<GroupPurchaseModel>> getCreatedGroupPurchases() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];

    final response = await _client
        .from('group_purchases')
        .select('*, products(*), group_purchase_participants(*)')
        .eq('creator_id', userId)
        .order('created_at', ascending: false);

    return (response as List)
        .map((json) => GroupPurchaseModel.fromJson(json))
        .toList();
  }

  // Générer le lien de partage
  static String generateShareLink(String shareCode) {
    return 'https://aldi.app/group/$shareCode';
  }

  // Message de partage WhatsApp
  static String generateWhatsAppMessage(GroupPurchaseModel group) {
    final savings = group.savingsPercentage.toStringAsFixed(0);
    return '''🛒 *Rejoins mon achat groupé sur AlDi !*

📦 ${group.productName}
💰 Prix normal: ${group.originalPrice.toInt()} FCFA
🔥 Prix groupé: ${group.currentPrice.toInt()} FCFA (-$savings%)

👥 ${group.currentParticipants}/${group.minParticipants} participants
⏰ Expire dans: ${_formatDuration(group.timeRemaining)}

🔗 Rejoins avec ce code: *${group.shareCode}*

Télécharge AlDi: https://aldi.app''';
  }

  static String _formatDuration(Duration duration) {
    if (duration.inDays > 0) {
      return '${duration.inDays}j ${duration.inHours % 24}h';
    } else if (duration.inHours > 0) {
      return '${duration.inHours}h ${duration.inMinutes % 60}min';
    } else {
      return '${duration.inMinutes}min';
    }
  }

  /// Finaliser l'achat groupé pour un participant (créer la commande)
  /// Cette méthode est appelée quand le groupe est accepté (status = 'accepted' ou 'success')
  static Future<Map<String, dynamic>> finalizeParticipantPurchase(
    String groupPurchaseId,
  ) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return {'success': false, 'error': 'Utilisateur non connecté'};
    }

    try {
      // Récupérer le groupe
      final group = await getGroupPurchaseById(groupPurchaseId);
      if (group == null) {
        return {'success': false, 'error': 'Groupe non trouvé'};
      }

      // Vérifier que le groupe est accepté ou en succès
      if (group.status != 'accepted' && group.status != 'success') {
        return {
          'success': false,
          'error':
              'Le groupe n\'est pas encore accepté. Statut actuel: ${group.status}',
        };
      }

      // Vérifier que l'utilisateur est participant
      final participation = await _client
          .from('group_purchase_participants')
          .select()
          .eq('group_purchase_id', groupPurchaseId)
          .eq('user_id', userId)
          .maybeSingle();

      if (participation == null) {
        return {
          'success': false,
          'error': 'Vous n\'êtes pas participant de ce groupe',
        };
      }

      // Vérifier si déjà payé
      if (participation['payment_status'] == 'paid') {
        return {'success': false, 'error': 'Vous avez déjà finalisé cet achat'};
      }

      // Vérifier si une commande existe déjà
      if (participation['order_id'] != null) {
        return {
          'success': false,
          'error': 'Une commande existe déjà pour cet achat',
          'order_id': participation['order_id'],
        };
      }

      // Récupérer les infos du produit et du shop
      final product = await _client
          .from('products')
          .select('*, shops(*)')
          .eq('id', group.productId)
          .single();

      final shopId = product['shop_id'];

      // Créer la commande
      final orderNumber =
          'GP${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}';

      final orderData = {
        'order_number': orderNumber,
        'customer_id': userId,
        'shop_id': shopId,
        'total_amount': group.currentPrice,
        'status': 'pending',
        'payment_method': 'cash', // Par défaut, peut être changé
        'delivery_mode':
            'pickup', // Par défaut retrait en boutique pour achats groupés
        'notes': 'Achat groupé #${group.shareCode}',
        'group_purchase_id': groupPurchaseId,
      };

      final orderResponse = await _client
          .from('orders')
          .insert(orderData)
          .select()
          .single();

      final orderId = orderResponse['id'];

      // Ajouter l'item de commande
      await _client.from('order_items').insert({
        'order_id': orderId,
        'product_id': group.productId,
        'quantity': 1,
        'unit_price': group.currentPrice,
        'total_price': group.currentPrice,
      });

      // Mettre à jour la participation avec l'ID de commande
      await _client
          .from('group_purchase_participants')
          .update({'order_id': orderId, 'payment_status': 'pending'})
          .eq('group_purchase_id', groupPurchaseId)
          .eq('user_id', userId);

      debugPrint('✅ Commande créée pour achat groupé: $orderId');

      return {
        'success': true,
        'order_id': orderId,
        'order_number': orderNumber,
        'message': 'Commande créée avec succès !',
      };
    } catch (e) {
      debugPrint('❌ Erreur finalisation achat groupé: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Marquer le paiement d'un participant comme effectué
  static Future<Map<String, dynamic>> markParticipantAsPaid(
    String groupPurchaseId,
    String participantUserId,
  ) async {
    try {
      await _client
          .from('group_purchase_participants')
          .update({'payment_status': 'paid'})
          .eq('group_purchase_id', groupPurchaseId)
          .eq('user_id', participantUserId);

      // Vérifier si tous les participants ont payé
      final group = await getGroupPurchaseById(groupPurchaseId);
      if (group != null && group.participants != null) {
        final allPaid = group.participants!.every(
          (p) => p.paymentStatus == 'paid',
        );

        if (allPaid) {
          // Tous ont payé, marquer le groupe comme complété
          await _client
              .from('group_purchases')
              .update({'status': 'completed'})
              .eq('id', groupPurchaseId);

          debugPrint(
            '🎉 Achat groupé $groupPurchaseId complété - tous les participants ont payé',
          );
        }
      }

      return {'success': true};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Vérifier si le participant actuel peut finaliser son achat
  static Future<Map<String, dynamic>> canFinalizeGroupPurchase(
    String groupPurchaseId,
  ) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return {'canFinalize': false, 'reason': 'Non connecté'};
    }

    try {
      final group = await getGroupPurchaseById(groupPurchaseId);
      if (group == null) {
        return {'canFinalize': false, 'reason': 'Groupe non trouvé'};
      }

      // Vérifier le statut du groupe
      if (group.status != 'accepted' && group.status != 'success') {
        String reason;
        switch (group.status) {
          case 'open':
            reason =
                'En attente de participants (${group.currentParticipants}/${group.minParticipants})';
            break;
          case 'pending':
            reason = 'En attente d\'acceptation par le vendeur';
            break;
          case 'completed':
            reason = 'Achat groupé déjà complété';
            break;
          case 'cancelled':
            reason = 'Achat groupé annulé';
            break;
          case 'failed':
            reason = 'Achat groupé échoué';
            break;
          default:
            reason = 'Statut: ${group.status}';
        }
        return {'canFinalize': false, 'reason': reason, 'status': group.status};
      }

      // Vérifier la participation
      final participation = await _client
          .from('group_purchase_participants')
          .select()
          .eq('group_purchase_id', groupPurchaseId)
          .eq('user_id', userId)
          .maybeSingle();

      if (participation == null) {
        return {'canFinalize': false, 'reason': 'Vous n\'êtes pas participant'};
      }

      if (participation['payment_status'] == 'paid') {
        return {
          'canFinalize': false,
          'reason': 'Vous avez déjà finalisé cet achat',
          'order_id': participation['order_id'],
        };
      }

      if (participation['order_id'] != null) {
        return {
          'canFinalize': false,
          'reason': 'Commande déjà créée, en attente de paiement',
          'order_id': participation['order_id'],
        };
      }

      return {
        'canFinalize': true,
        'price': group.currentPrice,
        'productName': group.productName,
      };
    } catch (e) {
      return {'canFinalize': false, 'reason': e.toString()};
    }
  }

  // ============================================================
  // NOUVEAU SYSTÈME DE PAIEMENT GROUPÉ
  // ============================================================

  /// Récupérer le statut de paiement complet d'un groupe
  static Future<Map<String, dynamic>> getGroupPaymentStatus(
    String groupPurchaseId,
  ) async {
    try {
      final group = await getGroupPurchaseById(groupPurchaseId);
      if (group == null) {
        return {'success': false, 'error': 'Groupe non trouvé'};
      }

      // Récupérer les détails de paiement des participants
      final participants = await _client
          .from('group_purchase_participants')
          .select('*, users:user_id(id, full_name, avatar_url)')
          .eq('group_purchase_id', groupPurchaseId);

      final totalAmount = group.currentPrice * group.currentParticipants;
      double paidAmount = 0;

      final participantsPayment = (participants as List).map((p) {
        final amountPaid = (p['amount_paid'] as num?)?.toDouble() ?? 0;
        paidAmount += amountPaid;
        return {
          'user_id': p['user_id'],
          'user_name': p['users']?['full_name'] ?? 'Participant',
          'avatar_url': p['users']?['avatar_url'],
          'amount_to_pay': group.currentPrice,
          'amount_paid': amountPaid,
          'payment_status': p['payment_status'] ?? 'pending',
          'paid_by': p['paid_by_user_id'],
          'paid_at': p['paid_at'],
        };
      }).toList();

      return {
        'success': true,
        'group_id': groupPurchaseId,
        'share_code': group.shareCode,
        'status': group.status,
        'product_name': group.productName,
        'unit_price': group.currentPrice,
        'participants_count': group.currentParticipants,
        'total_amount': totalAmount,
        'paid_amount': paidAmount,
        'remaining_amount': totalAmount - paidAmount,
        'is_fully_paid': paidAmount >= totalAmount,
        'participants': participantsPayment,
      };
    } catch (e) {
      debugPrint('❌ Erreur récupération statut paiement: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Initier le paiement pour l'achat groupé (après acceptation)
  /// Initialise les montants à payer pour chaque participant
  static Future<Map<String, dynamic>> initializeGroupPayment(
    String groupPurchaseId,
  ) async {
    try {
      final group = await getGroupPurchaseById(groupPurchaseId);
      if (group == null) {
        return {'success': false, 'error': 'Groupe non trouvé'};
      }

      // Vérifier que le groupe est accepté
      if (group.status != 'accepted' && group.status != 'success') {
        return {
          'success': false,
          'error': 'Le groupe doit être accepté pour initier les paiements',
        };
      }

      final unitPrice = group.currentPrice;
      final totalAmount = unitPrice * group.currentParticipants;

      // Mettre à jour chaque participant avec le montant à payer
      await _client
          .from('group_purchase_participants')
          .update({'amount_to_pay': unitPrice})
          .eq('group_purchase_id', groupPurchaseId);

      // Mettre à jour le groupe avec le total et la deadline
      final paymentDeadline = DateTime.now().add(const Duration(hours: 24));
      await _client.from('group_purchases').update({
        'total_amount': totalAmount,
        'paid_amount': 0,
        'payment_deadline': paymentDeadline.toIso8601String(),
        'status': 'payment_pending',
      }).eq('id', groupPurchaseId);

      debugPrint(
        '💰 Paiements initialisés pour groupe $groupPurchaseId - Total: $totalAmount FCFA',
      );

      return {
        'success': true,
        'total_amount': totalAmount,
        'unit_price': unitPrice,
        'payment_deadline': paymentDeadline.toIso8601String(),
      };
    } catch (e) {
      debugPrint('❌ Erreur initialisation paiement: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Enregistrer un paiement mobile pour l'achat groupé
  /// [amount] - Montant payé
  /// [paymentReference] - Référence du paiement mobile (Wave, OM, etc.)
  /// [targetUserIds] - Liste des user_id pour qui payer (null = payer pour soi)
  static Future<Map<String, dynamic>> recordGroupPayment({
    required String groupPurchaseId,
    required double amount,
    required String paymentReference,
    List<String>? targetUserIds,
  }) async {
    final payerId = _client.auth.currentUser?.id;
    if (payerId == null) {
      return {'success': false, 'error': 'Non connecté'};
    }

    try {
      final group = await getGroupPurchaseById(groupPurchaseId);
      if (group == null) {
        return {'success': false, 'error': 'Groupe non trouvé'};
      }

      if (group.status != 'payment_pending') {
        return {
          'success': false,
          'error': 'Le groupe n\'est pas en attente de paiement (statut: ${group.status})',
        };
      }

      // Si pas de cibles spécifiées, payer pour soi-même
      targetUserIds ??= [payerId];

      double remainingAmount = amount;
      final payments = <Map<String, dynamic>>[];

      // Payer pour chaque cible
      for (final targetId in targetUserIds) {
        if (remainingAmount <= 0) break;

        // Récupérer la dette du participant
        final participant = await _client
            .from('group_purchase_participants')
            .select()
            .eq('group_purchase_id', groupPurchaseId)
            .eq('user_id', targetId)
            .maybeSingle();

        if (participant == null) continue;

        final amountToPay = (participant['amount_to_pay'] as num?)?.toDouble() ?? 0;
        final alreadyPaid = (participant['amount_paid'] as num?)?.toDouble() ?? 0;
        final debt = amountToPay - alreadyPaid;

        if (debt <= 0) continue;

        final toPay = debt < remainingAmount ? debt : remainingAmount;

        // Enregistrer le paiement
        await _client.from('group_purchase_participants').update({
          'amount_paid': alreadyPaid + toPay,
          'paid_by_user_id': payerId,
          'payment_reference': paymentReference,
          'paid_at': DateTime.now().toIso8601String(),
          'payment_status': (alreadyPaid + toPay >= amountToPay) ? 'paid' : 'partial',
        }).eq('group_purchase_id', groupPurchaseId).eq('user_id', targetId);

        payments.add({
          'user_id': targetId,
          'amount': toPay,
        });

        remainingAmount -= toPay;
      }

      // S'il reste de l'argent, payer pour les autres participants
      if (remainingAmount > 0) {
        final otherParticipants = await _client
            .from('group_purchase_participants')
            .select()
            .eq('group_purchase_id', groupPurchaseId)
            .not('user_id', 'in', targetUserIds)
            .order('joined_at');

        for (final participant in (otherParticipants as List)) {
          if (remainingAmount <= 0) break;

          final targetId = participant['user_id'];
          final amountToPay = (participant['amount_to_pay'] as num?)?.toDouble() ?? 0;
          final alreadyPaid = (participant['amount_paid'] as num?)?.toDouble() ?? 0;
          final debt = amountToPay - alreadyPaid;

          if (debt <= 0) continue;

          final toPay = debt < remainingAmount ? debt : remainingAmount;

          await _client.from('group_purchase_participants').update({
            'amount_paid': alreadyPaid + toPay,
            'paid_by_user_id': payerId,
            'payment_reference': paymentReference,
            'paid_at': DateTime.now().toIso8601String(),
            'payment_status': (alreadyPaid + toPay >= amountToPay) ? 'paid' : 'partial',
          }).eq('group_purchase_id', groupPurchaseId).eq('user_id', targetId);

          payments.add({
            'user_id': targetId,
            'amount': toPay,
          });

          remainingAmount -= toPay;
        }
      }

      // Calculer le nouveau montant payé total
      final updatedParticipants = await _client
          .from('group_purchase_participants')
          .select('amount_paid')
          .eq('group_purchase_id', groupPurchaseId);

      double totalPaid = 0;
      for (final p in (updatedParticipants as List)) {
        totalPaid += (p['amount_paid'] as num?)?.toDouble() ?? 0;
      }

      // Mettre à jour le groupe
      await _client.from('group_purchases').update({
        'paid_amount': totalPaid,
      }).eq('id', groupPurchaseId);

      // Vérifier si tout est payé
      final totalAmount = group.currentPrice * group.currentParticipants;
      final isFullyPaid = totalPaid >= totalAmount;

      if (isFullyPaid) {
        // Mettre à jour le statut → les commandes seront créées par le trigger SQL
        await _client.from('group_purchases').update({
          'status': 'paid',
        }).eq('id', groupPurchaseId);

        debugPrint('🎉 Groupe $groupPurchaseId entièrement payé !');
      }

      return {
        'success': true,
        'payments': payments,
        'remaining_from_payment': remainingAmount,
        'total_paid': totalPaid,
        'total_amount': totalAmount,
        'is_fully_paid': isFullyPaid,
      };
    } catch (e) {
      debugPrint('❌ Erreur enregistrement paiement: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Vérifier si l'utilisateur peut payer pour le groupe
  static Future<Map<String, dynamic>> canPayForGroup(
    String groupPurchaseId,
  ) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return {'canPay': false, 'reason': 'Non connecté'};
    }

    try {
      final group = await getGroupPurchaseById(groupPurchaseId);
      if (group == null) {
        return {'canPay': false, 'reason': 'Groupe non trouvé'};
      }

      // Vérifier le statut
      if (group.status != 'payment_pending') {
        String reason;
        switch (group.status) {
          case 'open':
            reason = 'En attente de participants';
            break;
          case 'pending':
            reason = 'En attente d\'acceptation par le vendeur';
            break;
          case 'accepted':
          case 'success':
            reason = 'Les paiements n\'ont pas encore été initialisés';
            break;
          case 'paid':
            reason = 'Déjà entièrement payé';
            break;
          case 'processing':
          case 'completed':
            reason = 'Commandes déjà en cours/terminées';
            break;
          default:
            reason = 'Statut: ${group.status}';
        }
        return {'canPay': false, 'reason': reason, 'status': group.status};
      }

      // Vérifier la participation
      final participant = await _client
          .from('group_purchase_participants')
          .select()
          .eq('group_purchase_id', groupPurchaseId)
          .eq('user_id', userId)
          .maybeSingle();

      if (participant == null) {
        return {'canPay': false, 'reason': 'Vous n\'êtes pas participant'};
      }

      final amountToPay = (participant['amount_to_pay'] as num?)?.toDouble() ?? 0;
      final amountPaid = (participant['amount_paid'] as num?)?.toDouble() ?? 0;
      final myDebt = amountToPay - amountPaid;

      // Calculer le montant total restant pour le groupe
      final totalAmount = group.currentPrice * group.currentParticipants;
      final statusResult = await getGroupPaymentStatus(groupPurchaseId);
      final paidAmount = (statusResult['paid_amount'] as num?)?.toDouble() ?? 0;
      final groupRemaining = totalAmount - paidAmount;

      return {
        'canPay': true,
        'my_amount_to_pay': amountToPay,
        'my_amount_paid': amountPaid,
        'my_remaining': myDebt,
        'group_total': totalAmount,
        'group_paid': paidAmount,
        'group_remaining': groupRemaining,
        'unit_price': group.currentPrice,
        'participants_count': group.currentParticipants,
      };
    } catch (e) {
      return {'canPay': false, 'reason': e.toString()};
    }
  }

  // S'abonner aux mises à jour en temps réel
  static RealtimeChannel subscribeToGroupPurchase(
    String groupPurchaseId,
    void Function(GroupPurchaseModel) onUpdate,
  ) {
    return _client
        .channel('group_purchase_$groupPurchaseId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'group_purchase_participants',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'group_purchase_id',
            value: groupPurchaseId,
          ),
          callback: (payload) async {
            final updated = await getGroupPurchaseById(groupPurchaseId);
            if (updated != null) {
              onUpdate(updated);
            }
          },
        )
        .subscribe();
  }
}
