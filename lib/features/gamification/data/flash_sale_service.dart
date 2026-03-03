import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/services/supabase_service.dart';
import '../domain/flash_sale_model.dart';

class FlashSaleService {
  static final _client = SupabaseService.client;

  // Récupérer toutes les ventes flash actives ou à venir
  static Future<List<FlashSaleModel>> getActiveFlashSales() async {
    final response = await _client
        .from('flash_sales')
        .select('*, products(*)')
        .inFilter('status', ['scheduled', 'active'])
        .order('starts_at', ascending: true);

    return (response as List)
        .map((json) => FlashSaleModel.fromJson(json))
        .toList();
  }

  // Récupérer les ventes flash en cours uniquement
  static Future<List<FlashSaleModel>> getCurrentFlashSales() async {
    final now = DateTime.now().toIso8601String();
    
    final response = await _client
        .from('flash_sales')
        .select('*, products(*)')
        .eq('status', 'active')
        .lte('starts_at', now)
        .gte('ends_at', now)
        .order('ends_at', ascending: true);

    return (response as List)
        .map((json) => FlashSaleModel.fromJson(json))
        .toList();
  }

  // Récupérer les ventes flash à venir
  static Future<List<FlashSaleModel>> getUpcomingFlashSales() async {
    final now = DateTime.now().toIso8601String();
    
    final response = await _client
        .from('flash_sales')
        .select('*, products(*)')
        .eq('status', 'scheduled')
        .gte('starts_at', now)
        .order('starts_at', ascending: true);

    return (response as List)
        .map((json) => FlashSaleModel.fromJson(json))
        .toList();
  }

  // Récupérer une vente flash par ID
  static Future<FlashSaleModel?> getFlashSaleById(String id) async {
    final response = await _client
        .from('flash_sales')
        .select('*, products(*)')
        .eq('id', id)
        .maybeSingle();

    if (response == null) return null;
    return FlashSaleModel.fromJson(response);
  }

  // Acheter dans une vente flash
  static Future<Map<String, dynamic>> purchaseFlashSale({
    required String flashSaleId,
    required int quantity,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return {'success': false, 'message': 'Utilisateur non connecté'};
    }

    try {
      // Vérifier si l'utilisateur a déjà acheté
      final existingPurchase = await _client
          .from('flash_sale_purchases')
          .select()
          .eq('flash_sale_id', flashSaleId)
          .eq('user_id', userId)
          .maybeSingle();

      if (existingPurchase != null) {
        return {'success': false, 'message': 'Vous avez déjà participé à cette vente flash'};
      }

      // Récupérer la vente flash
      final flashSale = await getFlashSaleById(flashSaleId);
      if (flashSale == null) {
        return {'success': false, 'message': 'Vente flash introuvable'};
      }

      if (!flashSale.isActive) {
        return {'success': false, 'message': 'Cette vente flash n\'est plus active'};
      }

      if (flashSale.isSoldOut) {
        return {'success': false, 'message': 'Stock épuisé !'};
      }

      if (quantity > flashSale.maxPerUser) {
        return {'success': false, 'message': 'Maximum ${flashSale.maxPerUser} par personne'};
      }

      if (quantity > flashSale.remainingStock) {
        return {'success': false, 'message': 'Stock insuffisant'};
      }

      // Enregistrer l'achat
      await _client.from('flash_sale_purchases').insert({
        'flash_sale_id': flashSaleId,
        'user_id': userId,
        'quantity': quantity,
      });

      // Mettre à jour le compteur de ventes
      await _client
          .from('flash_sales')
          .update({'sold_count': flashSale.soldCount + quantity})
          .eq('id', flashSaleId);

      return {
        'success': true, 
        'message': 'Achat réussi ! Finalisez votre commande.',
        'flash_sale': flashSale,
        'quantity': quantity,
        'total_price': flashSale.flashPrice * quantity,
      };
    } catch (e) {
      return {'success': false, 'message': 'Erreur: ${e.toString()}'};
    }
  }

  // Créer une vente flash (pour les vendeurs)
  static Future<FlashSaleModel?> createFlashSale({
    required String productId,
    required double originalPrice,
    required double flashPrice,
    required int totalStock,
    required DateTime startsAt,
    required DateTime endsAt,
    String? title,
    String? description,
    int maxPerUser = 1,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;

    try {
      final response = await _client.from('flash_sales').insert({
        'product_id': productId,
        'vendor_id': userId,
        'original_price': originalPrice,
        'flash_price': flashPrice,
        'total_stock': totalStock,
        'starts_at': startsAt.toIso8601String(),
        'ends_at': endsAt.toIso8601String(),
        'title': title,
        'description': description,
        'max_per_user': maxPerUser,
        'status': DateTime.now().isAfter(startsAt) ? 'active' : 'scheduled',
      }).select().single();

      return FlashSaleModel.fromJson(response);
    } catch (e) {
      print('Erreur création vente flash: $e');
      return null;
    }
  }

  // Annuler une vente flash
  static Future<bool> cancelFlashSale(String flashSaleId) async {
    try {
      await _client
          .from('flash_sales')
          .update({'status': 'cancelled'})
          .eq('id', flashSaleId);
      return true;
    } catch (e) {
      return false;
    }
  }

  // S'abonner aux mises à jour en temps réel
  static RealtimeChannel subscribeToFlashSales(
    void Function(FlashSaleModel) onUpdate,
  ) {
    return _client
        .channel('flash_sales_channel')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'flash_sales',
          callback: (payload) async {
            final updated = await getFlashSaleById(payload.newRecord['id']);
            if (updated != null) {
              onUpdate(updated);
            }
          },
        )
        .subscribe();
  }

  // Récupérer les ventes flash d'un vendeur
  static Future<List<FlashSaleModel>> getVendorFlashSales(String vendorId) async {
    final response = await _client
        .from('flash_sales')
        .select('*, products(*)')
        .eq('vendor_id', vendorId)
        .order('created_at', ascending: false);

    return (response as List)
        .map((json) => FlashSaleModel.fromJson(json))
        .toList();
  }
}
