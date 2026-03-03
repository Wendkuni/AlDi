import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Service pour gérer les avis sur les livreurs
class DeliveryReviewService {
  final _supabase = Supabase.instance.client;

  /// Vérifier si l'utilisateur peut noter une livraison
  Future<Map<String, dynamic>> canRateDelivery(String orderId) async {
    try {
      final response = await _supabase.rpc(
        'can_rate_delivery',
        params: {'p_order_id': orderId},
      );
      return Map<String, dynamic>.from(response as Map);
    } catch (e) {
      debugPrint('Erreur can_rate_delivery: $e');
      return {'can_rate': false, 'reason': 'Erreur: $e'};
    }
  }

  /// Soumettre un avis sur un livreur
  Future<Map<String, dynamic>> submitReview({
    required String orderId,
    required String deliveryPersonId,
    required int rating,
    String? comment,
    List<String> tags = const [],
  }) async {
    try {
      final response = await _supabase.rpc(
        'submit_delivery_review',
        params: {
          'p_order_id': orderId,
          'p_delivery_person_id': deliveryPersonId,
          'p_rating': rating,
          'p_comment': comment,
          'p_tags': tags,
        },
      );
      return Map<String, dynamic>.from(response as Map);
    } catch (e) {
      debugPrint('Erreur submit_delivery_review: $e');
      return {'success': false, 'error': 'Erreur: $e'};
    }
  }

  /// Récupérer les statistiques d'un livreur
  Future<Map<String, dynamic>> getDeliveryPersonStats(
    String deliveryPersonId,
  ) async {
    try {
      final response = await _supabase.rpc(
        'get_delivery_person_stats',
        params: {'p_delivery_person_id': deliveryPersonId},
      );
      return Map<String, dynamic>.from(response as Map);
    } catch (e) {
      debugPrint('Erreur get_delivery_person_stats: $e');
      return {
        'average_rating': 0.0,
        'total_reviews': 0,
      };
    }
  }

  /// Récupérer les avis d'un livreur
  Future<List<Map<String, dynamic>>> getDeliveryPersonReviews(
    String deliveryPersonId, {
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      final response = await _supabase
          .from('delivery_reviews')
          .select('''
            id,
            rating,
            comment,
            tags,
            created_at,
            profiles:customer_id (
              full_name,
              photo_url
            )
          ''')
          .eq('delivery_person_id', deliveryPersonId)
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);

      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      debugPrint('Erreur getDeliveryPersonReviews: $e');
      return [];
    }
  }

  /// Récupérer les avis laissés par un client
  Future<List<Map<String, dynamic>>> getCustomerReviews({
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return [];

      final response = await _supabase
          .from('delivery_reviews')
          .select('''
            id,
            rating,
            comment,
            tags,
            created_at,
            order_id,
            delivery_persons:delivery_person_id (
              id,
              profiles:user_id (
                full_name,
                photo_url
              )
            )
          ''')
          .eq('customer_id', userId)
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);

      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      debugPrint('Erreur getCustomerReviews: $e');
      return [];
    }
  }

  /// Vérifier si une commande a déjà été notée
  Future<bool> hasReviewedOrder(String orderId) async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return true;

      final response = await _supabase
          .from('delivery_reviews')
          .select('id')
          .eq('order_id', orderId)
          .eq('customer_id', userId)
          .maybeSingle();

      return response != null;
    } catch (e) {
      debugPrint('Erreur hasReviewedOrder: $e');
      return true;
    }
  }

  /// Récupérer les commandes livrées non notées
  Future<List<Map<String, dynamic>>> getUnratedDeliveredOrders() async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return [];

      // Récupérer les commandes livrées
      final orders = await _supabase
          .from('orders')
          .select('''
            id,
            delivered_at,
            delivery_person_id,
            delivery_persons:delivery_person_id (
              id,
              profiles:user_id (
                full_name,
                photo_url
              )
            )
          ''')
          .eq('user_id', userId)
          .eq('status', 'delivered')
          .not('delivery_person_id', 'is', null)
          .order('delivered_at', ascending: false)
          .limit(10);

      // Récupérer les commandes déjà notées
      final reviewedOrderIds = await _supabase
          .from('delivery_reviews')
          .select('order_id')
          .eq('customer_id', userId);

      final reviewedIds =
          (reviewedOrderIds as List).map((r) => r['order_id']).toSet();

      // Filtrer les commandes non notées
      return List<Map<String, dynamic>>.from(orders as List)
          .where((order) => !reviewedIds.contains(order['id']))
          .toList();
    } catch (e) {
      debugPrint('Erreur getUnratedDeliveredOrders: $e');
      return [];
    }
  }
}
