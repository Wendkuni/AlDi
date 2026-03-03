import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Service pour gérer les publicités
class AdsService {
  final _supabase = Supabase.instance.client;

  // ============================================
  // RÉCUPÉRER LES PUBS ACTIVES (pour affichage)
  // ============================================

  /// Récupérer les pubs actives pour un placement donné
  Future<List<Map<String, dynamic>>> getActiveAds(String placement) async {
    try {
      final now = DateTime.now().toIso8601String();
      final response = await _supabase
          .from('ads')
          .select()
          .eq('placement', placement)
          .eq('is_active', true)
          .eq('is_approved', true)
          .lte('starts_at', now)
          .gte('ends_at', now)
          .order('created_at', ascending: false);

      // Incrémenter les impressions pour chaque pub retournée
      for (var ad in response) {
        _incrementImpressions(ad['id']);
      }

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('Error getting active ads: $e');
      return [];
    }
  }

  /// Incrémenter les impressions (en arrière-plan)
  Future<void> _incrementImpressions(String adId) async {
    try {
      await _supabase.rpc('increment_ad_impressions', params: {'ad_id': adId});
    } catch (e) {
      debugPrint('Error incrementing impressions: $e');
    }
  }

  /// Enregistrer un clic sur une pub
  Future<void> recordClick(String adId) async {
    try {
      await _supabase.rpc('increment_ad_clicks', params: {'ad_id': adId});
    } catch (e) {
      debugPrint('Error recording click: $e');
    }
  }

  // ============================================
  // ADMIN: GESTION DES PUBS
  // ============================================

  /// Récupérer toutes les pubs (admin)
  Future<List<Map<String, dynamic>>> getAllAds({
    String? status, // 'active', 'pending', 'expired', 'all'
    String? placement,
  }) async {
    try {
      var query = _supabase.from('ads').select();

      if (placement != null) {
        query = query.eq('placement', placement);
      }

      if (status != null && status != 'all') {
        final now = DateTime.now().toIso8601String();
        switch (status) {
          case 'active':
            query = query
                .eq('is_active', true)
                .eq('is_approved', true)
                .lte('starts_at', now)
                .gte('ends_at', now);
            break;
          case 'pending':
            query = query.eq('is_approved', false);
            break;
          case 'expired':
            query = query.lt('ends_at', now);
            break;
        }
      }

      final response = await query.order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('Error getting all ads: $e');
      return [];
    }
  }

  /// Créer une nouvelle pub
  Future<bool> createAd(Map<String, dynamic> adData) async {
    try {
      await _supabase.from('ads').insert(adData);
      return true;
    } catch (e) {
      debugPrint('Error creating ad: $e');
      return false;
    }
  }

  /// Mettre à jour une pub
  Future<bool> updateAd(String adId, Map<String, dynamic> updates) async {
    try {
      updates['updated_at'] = DateTime.now().toIso8601String();
      await _supabase.from('ads').update(updates).eq('id', adId);
      return true;
    } catch (e) {
      debugPrint('Error updating ad: $e');
      return false;
    }
  }

  /// Approuver/Rejeter une pub
  Future<bool> setApprovalStatus(String adId, bool isApproved) async {
    return updateAd(adId, {'is_approved': isApproved});
  }

  /// Activer/Désactiver une pub
  Future<bool> setActiveStatus(String adId, bool isActive) async {
    return updateAd(adId, {'is_active': isActive});
  }

  /// Supprimer une pub
  Future<bool> deleteAd(String adId) async {
    try {
      await _supabase.from('ads').delete().eq('id', adId);
      return true;
    } catch (e) {
      debugPrint('Error deleting ad: $e');
      return false;
    }
  }

  // ============================================
  // ADMIN: DEMANDES DE PUB
  // ============================================

  /// Récupérer les demandes de pub
  Future<List<Map<String, dynamic>>> getAdRequests({String? status}) async {
    try {
      var query = _supabase.from('ad_requests').select();

      if (status != null && status != 'all') {
        query = query.eq('status', status);
      }

      final response = await query.order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('Error getting ad requests: $e');
      return [];
    }
  }

  /// Traiter une demande de pub
  Future<bool> processAdRequest(
    String requestId, 
    String status, 
    {String? adminNotes}
  ) async {
    try {
      await _supabase.from('ad_requests').update({
        'status': status,
        'admin_notes': adminNotes,
        'processed_at': DateTime.now().toIso8601String(),
      }).eq('id', requestId);
      return true;
    } catch (e) {
      debugPrint('Error processing ad request: $e');
      return false;
    }
  }

  // ============================================
  // STATISTIQUES
  // ============================================

  /// Obtenir les stats des pubs
  Future<Map<String, dynamic>> getAdsStats() async {
    try {
      final allAds = await getAllAds();
      final now = DateTime.now();

      int totalAds = allAds.length;
      int activeAds = 0;
      int pendingAds = 0;
      int expiredAds = 0;
      int totalImpressions = 0;
      int totalClicks = 0;
      double totalRevenue = 0;

      for (var ad in allAds) {
        final startsAt = DateTime.tryParse(ad['starts_at'] ?? '');
        final endsAt = DateTime.tryParse(ad['ends_at'] ?? '');
        final isApproved = ad['is_approved'] == true;
        final isActive = ad['is_active'] == true;

        if (!isApproved) {
          pendingAds++;
        } else if (endsAt != null && endsAt.isBefore(now)) {
          expiredAds++;
        } else if (isActive && isApproved && 
                   startsAt != null && startsAt.isBefore(now) &&
                   endsAt != null && endsAt.isAfter(now)) {
          activeAds++;
        }

        totalImpressions += (ad['impressions'] as int?) ?? 0;
        totalClicks += (ad['clicks'] as int?) ?? 0;
        totalRevenue += (ad['total_price'] as num?)?.toDouble() ?? 0;
      }

      // CTR (Click-Through Rate)
      double ctr = totalImpressions > 0 
          ? (totalClicks / totalImpressions) * 100 
          : 0;

      return {
        'total_ads': totalAds,
        'active_ads': activeAds,
        'pending_ads': pendingAds,
        'expired_ads': expiredAds,
        'total_impressions': totalImpressions,
        'total_clicks': totalClicks,
        'ctr': ctr,
        'total_revenue': totalRevenue,
      };
    } catch (e) {
      debugPrint('Error getting ads stats: $e');
      return {};
    }
  }

  // ============================================
  // PLACEMENTS DISPONIBLES
  // ============================================

  static const List<Map<String, String>> availablePlacements = [
    {'id': 'home_banner', 'name': 'Bannière Accueil', 'description': 'Carousel en haut de l\'accueil'},
    {'id': 'products_page', 'name': 'Page Produits', 'description': 'Bannière sur la page produits'},
    {'id': 'checkout', 'name': 'Checkout', 'description': 'Bannière au paiement'},
    {'id': 'live_streams', 'name': 'Lives', 'description': 'Publicité pendant les lives'},
    {'id': 'search_results', 'name': 'Résultats Recherche', 'description': 'Dans les résultats de recherche'},
  ];

  static String getPlacementName(String placementId) {
    final placement = availablePlacements.firstWhere(
      (p) => p['id'] == placementId,
      orElse: () => {'name': placementId},
    );
    return placement['name'] ?? placementId;
  }
}
