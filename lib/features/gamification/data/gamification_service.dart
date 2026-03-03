import 'package:flutter/foundation.dart';
import '../../../core/services/supabase_service.dart';
import '../domain/user_points_model.dart';
import '../domain/coupon_model.dart';

class GamificationService {
  static final _client = SupabaseService.client;

  // ============================================
  // POINTS & FIDÉLITÉ
  // ============================================

  // Récupérer les points de l'utilisateur connecté
  static Future<UserPointsModel?> getUserPoints() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;

    final response = await _client
        .from('user_points')
        .select()
        .eq('user_id', userId)
        .maybeSingle();

    if (response == null) {
      // Créer automatiquement le profil de points
      final created = await _client.from('user_points').insert({
        'user_id': userId,
        'total_points': 0,
        'available_points': 0,
        'used_points': 0,
        'loyalty_level': 'bronze',
      }).select().single();
      return UserPointsModel.fromJson(created);
    }
    
    return UserPointsModel.fromJson(response);
  }

  // Récupérer l'historique des points
  static Future<List<PointsHistoryModel>> getPointsHistory({int limit = 50}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];

    final response = await _client
        .from('points_history')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(limit);

    return (response as List)
        .map((json) => PointsHistoryModel.fromJson(json))
        .toList();
  }

  // ============================================
  // CHECK-IN QUOTIDIEN
  // ============================================

  // Effectuer le check-in quotidien
  static Future<Map<String, dynamic>> performDailyCheckin() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return {'success': false, 'message': 'Utilisateur non connecté'};
    }

    try {
      // Appeler la fonction PostgreSQL
      final response = await _client.rpc('perform_daily_checkin', params: {
        'p_user_id': userId,
      });

      if (response != null && response is List && response.isNotEmpty) {
        final result = response.first;
        return {
          'success': result['success'] as bool,
          'points_earned': result['points_earned'] as int? ?? 0,
          'streak_bonus': result['streak_bonus'] as int? ?? 0,
          'current_streak': result['current_streak'] as int? ?? 0,
          'message': result['message'] as String,
        };
      }
      
      return {'success': false, 'message': 'Erreur lors du check-in'};
    } catch (e) {
      // Fallback si la fonction n'existe pas
      try {
        return await _performCheckinFallback(userId);
      } catch (fallbackError) {
        // Si le fallback échoue aussi (tables n'existent pas)
        return {
          'success': false, 
          'message': 'Fonctionnalité non disponible. Contactez le support. (Tables manquantes)'
        };
      }
    }
  }

  // Fallback pour le check-in (si la fonction SQL n'existe pas)
  static Future<Map<String, dynamic>> _performCheckinFallback(String userId) async {
    final today = DateTime.now();
    final todayStr = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

    // Vérifier si déjà check-in aujourd'hui
    final existingCheckin = await _client
        .from('daily_checkins')
        .select()
        .eq('user_id', userId)
        .eq('checkin_date', todayStr)
        .maybeSingle();

    if (existingCheckin != null) {
      return {
        'success': false,
        'message': 'Vous avez déjà fait votre check-in aujourd\'hui',
      };
    }

    // Récupérer les infos actuelles
    var userPoints = await getUserPoints();
    
    // Calculer le streak
    int newStreak = 1;
    if (userPoints != null && userPoints.lastCheckinDate != null) {
      final yesterday = today.subtract(const Duration(days: 1));
      if (userPoints.lastCheckinDate!.day == yesterday.day &&
          userPoints.lastCheckinDate!.month == yesterday.month &&
          userPoints.lastCheckinDate!.year == yesterday.year) {
        newStreak = userPoints.currentStreak + 1;
      }
    }

    // Calculer les bonus
    int basePoints = 10;
    int streakBonus = 0;
    if (newStreak >= 30) {
      streakBonus = 100;
    } else if (newStreak >= 14) {
      streakBonus = 50;
    } else if (newStreak >= 7) {
      streakBonus = 30;
    } else if (newStreak >= 3) {
      streakBonus = 15;
    }

    int totalPoints = basePoints + streakBonus;

    // Enregistrer le check-in
    await _client.from('daily_checkins').insert({
      'user_id': userId,
      'checkin_date': todayStr,
      'points_earned': basePoints,
      'streak_bonus': streakBonus,
      'streak_day': newStreak,
    });

    // Mettre à jour les points
    final currentPoints = userPoints?.availablePoints ?? 0;
    final currentTotal = userPoints?.totalPoints ?? 0;
    final currentCheckins = userPoints?.totalCheckins ?? 0;
    final longestStreak = userPoints?.longestStreak ?? 0;

    await _client.from('user_points').upsert({
      'user_id': userId,
      'total_points': currentTotal + totalPoints,
      'available_points': currentPoints + totalPoints,
      'total_checkins': currentCheckins + 1,
      'current_streak': newStreak,
      'longest_streak': newStreak > longestStreak ? newStreak : longestStreak,
      'last_checkin_date': todayStr,
      'updated_at': DateTime.now().toIso8601String(),
    });

    // Enregistrer dans l'historique
    await _client.from('points_history').insert({
      'user_id': userId,
      'points': totalPoints,
      'balance_after': currentPoints + totalPoints,
      'transaction_type': 'checkin',
      'description': 'Check-in jour $newStreak${streakBonus > 0 ? ' (+$streakBonus bonus streak)' : ''}',
    });

    return {
      'success': true,
      'points_earned': basePoints,
      'streak_bonus': streakBonus,
      'current_streak': newStreak,
      'message': 'Check-in réussi ! +$totalPoints points',
    };
  }

  // Récupérer l'historique des check-ins
  static Future<List<DailyCheckinModel>> getCheckinHistory({int days = 30}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];

    final fromDate = DateTime.now().subtract(Duration(days: days));
    
    final response = await _client
        .from('daily_checkins')
        .select()
        .eq('user_id', userId)
        .gte('checkin_date', fromDate.toIso8601String().split('T')[0])
        .order('checkin_date', ascending: false);

    return (response as List)
        .map((json) => DailyCheckinModel.fromJson(json))
        .toList();
  }

  // ============================================
  // COUPONS
  // ============================================

  // Récupérer les coupons disponibles à collecter
  static Future<List<CouponModel>> getAvailableCoupons() async {
    final now = DateTime.now().toIso8601String();
    
    final response = await _client
        .from('coupons')
        .select()
        .eq('is_active', true)
        .lte('starts_at', now)
        .or('expires_at.is.null,expires_at.gte.$now')
        .order('created_at', ascending: false);

    return (response as List)
        .map((json) => CouponModel.fromJson(json))
        .toList();
  }

  // Récupérer les coupons de l'utilisateur
  static Future<List<UserCouponModel>> getUserCoupons({bool unusedOnly = true}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];

    var query = _client
        .from('user_coupons')
        .select('*, coupons(*)')
        .eq('user_id', userId);

    if (unusedOnly) {
      query = query.eq('is_used', false);
    }

    final response = await query.order('collected_at', ascending: false);

    return (response as List)
        .map((json) => UserCouponModel.fromJson(json))
        .toList();
  }

  // Collecter un coupon
  static Future<Map<String, dynamic>> collectCoupon(String couponId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return {'success': false, 'message': 'Utilisateur non connecté'};
    }

    try {
      // Vérifier si déjà collecté
      final existing = await _client
          .from('user_coupons')
          .select()
          .eq('user_id', userId)
          .eq('coupon_id', couponId)
          .maybeSingle();

      if (existing != null) {
        return {'success': false, 'message': 'Vous avez déjà collecté ce coupon'};
      }

      // Collecter le coupon
      await _client.from('user_coupons').insert({
        'user_id': userId,
        'coupon_id': couponId,
      });

      return {'success': true, 'message': 'Coupon collecté avec succès !'};
    } catch (e) {
      return {'success': false, 'message': 'Erreur: ${e.toString()}'};
    }
  }

  // Appliquer un coupon (vérifier la validité)
  static Future<Map<String, dynamic>> applyCoupon(String couponCode, double orderAmount) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return {'success': false, 'message': 'Utilisateur non connecté'};
    }

    try {
      // Chercher le coupon
      final coupon = await _client
          .from('coupons')
          .select()
          .eq('code', couponCode.toUpperCase())
          .eq('is_active', true)
          .maybeSingle();

      if (coupon == null) {
        return {'success': false, 'message': 'Code promo invalide'};
      }

      final couponModel = CouponModel.fromJson(coupon);

      if (!couponModel.isValid) {
        if (couponModel.isExpired) {
          return {'success': false, 'message': 'Ce coupon a expiré'};
        }
        if (couponModel.hasReachedLimit) {
          return {'success': false, 'message': 'Ce coupon n\'est plus disponible'};
        }
        return {'success': false, 'message': 'Ce coupon n\'est pas valide'};
      }

      if (orderAmount < couponModel.minOrderAmount) {
        return {
          'success': false, 
          'message': 'Montant minimum: ${couponModel.minOrderAmount.toInt()} FCFA'
        };
      }

      // Vérifier les utilisations de ce coupon par l'utilisateur
      final uses = await _client
          .from('coupon_uses')
          .select()
          .eq('user_id', userId)
          .eq('coupon_id', couponModel.id);

      if ((uses as List).length >= couponModel.maxUsesPerUser) {
        return {'success': false, 'message': 'Vous avez déjà utilisé ce coupon'};
      }

      final discount = couponModel.calculateDiscount(orderAmount);

      return {
        'success': true,
        'coupon': couponModel,
        'discount': discount,
        'message': 'Coupon appliqué: -${discount.toInt()} FCFA',
      };
    } catch (e) {
      return {'success': false, 'message': 'Erreur: ${e.toString()}'};
    }
  }

  // ============================================
  // UTILISATION DES POINTS
  // ============================================

  // Échanger des points contre une réduction
  static Future<Map<String, dynamic>> redeemPoints(int points, String description) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return {'success': false, 'message': 'Utilisateur non connecté'};
    }

    final userPoints = await getUserPoints();
    if (userPoints == null || userPoints.availablePoints < points) {
      return {'success': false, 'message': 'Points insuffisants'};
    }

    try {
      // Déduire les points
      await _client.from('user_points').update({
        'available_points': userPoints.availablePoints - points,
        'used_points': userPoints.usedPoints + points,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('user_id', userId);

      // Enregistrer dans l'historique
      await _client.from('points_history').insert({
        'user_id': userId,
        'points': -points,
        'balance_after': userPoints.availablePoints - points,
        'transaction_type': 'redeem',
        'description': description,
      });

      // Conversion: 100 points = 50 FCFA
      final discount = (points / 100) * 50;

      return {
        'success': true,
        'points_used': points,
        'discount_fcfa': discount,
        'message': '$points points échangés contre ${discount.toInt()} FCFA',
      };
    } catch (e) {
      return {'success': false, 'message': 'Erreur: ${e.toString()}'};
    }
  }

  // Ajouter des points (après achat, avis, etc.)
  static Future<bool> addPoints({
    required int points,
    required String transactionType,
    String? referenceId,
    String? description,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      debugPrint('❌ addPoints: Utilisateur non connecté');
      return false;
    }

    try {
      debugPrint('📊 addPoints: Ajout de $points points pour $transactionType');
      
      final userPoints = await getUserPoints();
      final currentPoints = userPoints?.availablePoints ?? 0;
      final totalPoints = userPoints?.totalPoints ?? 0;

      debugPrint('📊 Points actuels: $currentPoints, Total: $totalPoints');

      await _client.from('user_points').upsert({
        'user_id': userId,
        'total_points': totalPoints + points,
        'available_points': currentPoints + points,
        'updated_at': DateTime.now().toIso8601String(),
      });

      debugPrint('✅ user_points mis à jour');

      await _client.from('points_history').insert({
        'user_id': userId,
        'points': points,
        'balance_after': currentPoints + points,
        'transaction_type': transactionType,
        'reference_id': referenceId,
        'description': description ?? 'Gain de points',
      });

      debugPrint('✅ points_history créé. Nouveau solde: ${currentPoints + points}');
      return true;
    } catch (e) {
      debugPrint('❌ addPoints erreur: $e');
      return false;
    }
  }

  // ============================================
  // ROUE DE LA FORTUNE
  // ============================================

  // Récupérer le nombre de spins aujourd'hui
  static Future<int> getSpinsToday() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return 0;

    final today = DateTime.now();
    final todayStr = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

    try {
      final response = await _client
          .from('spin_history')
          .select('id')
          .eq('user_id', userId)
          .gte('created_at', '${todayStr}T00:00:00')
          .lte('created_at', '${todayStr}T23:59:59');

      return (response as List).length;
    } catch (e) {
      // Table n'existe peut-être pas encore
      return 0;
    }
  }

  // Déduire des points pour le spin
  static Future<bool> deductPoints(int points, String reason) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return false;

    try {
      final userPoints = await getUserPoints();
      if (userPoints == null || userPoints.availablePoints < points) {
        return false;
      }

      await _client.from('user_points').update({
        'available_points': userPoints.availablePoints - points,
        'used_points': userPoints.usedPoints + points,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('user_id', userId);

      await _client.from('points_history').insert({
        'user_id': userId,
        'points': -points,
        'balance_after': userPoints.availablePoints - points,
        'transaction_type': 'spin_cost',
        'description': reason,
      });

      return true;
    } catch (e) {
      return false;
    }
  }

  // Enregistrer le résultat du spin
  static Future<Map<String, dynamic>> recordSpinResult({
    required String rewardType, // points, coupon_percent, coupon_fixed, nothing
    required int value,
    required String label,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      debugPrint('❌ recordSpinResult: Non connecté');
      return {'success': false, 'message': 'Non connecté'};
    }

    try {
      debugPrint('🎰 recordSpinResult: $rewardType - $value ($label)');
      
      // Enregistrer le spin
      await _client.from('spin_history').insert({
        'user_id': userId,
        'reward_type': rewardType,
        'reward_value': value,
        'reward_label': label,
      });
      debugPrint('✅ spin_history créé');

      // Appliquer la récompense
      if (rewardType == 'points' && value > 0) {
        // Ajouter les points gagnés
        debugPrint('📊 Ajout de $value points...');
        final success = await addPoints(
          points: value,
          transactionType: 'spin_win',
          description: 'Roue de la fortune: $label',
        );
        debugPrint('📊 Résultat addPoints: $success');
        return {
          'success': true,
          'message': '+$value points !',
          'reward_type': 'points',
          'value': value,
        };
      } else if (rewardType == 'coupon_percent' || rewardType == 'coupon_fixed') {
        // Créer un coupon pour l'utilisateur
        final couponResult = await _createSpinCoupon(
          userId: userId,
          type: rewardType,
          value: value,
        );
        return {
          'success': true,
          'message': rewardType == 'coupon_percent' ? 'Coupon -$value% obtenu !' : 'Coupon ${value}F obtenu !',
          'reward_type': rewardType,
          'value': value,
          'coupon_code': couponResult['code'],
        };
      }

      return {
        'success': true,
        'message': 'Pas de chance cette fois !',
        'reward_type': 'nothing',
        'value': 0,
      };
    } catch (e) {
      debugPrint('❌ recordSpinResult erreur: $e');
      return {'success': false, 'message': 'Erreur: $e'};
    }
  }

  // Créer un coupon de spin
  static Future<Map<String, dynamic>> _createSpinCoupon({
    required String userId,
    required String type,
    required int value,
  }) async {
    final code = 'SPIN${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}';
    final expiresAt = DateTime.now().add(const Duration(days: 7));

    final couponType = type == 'coupon_percent' ? 'percentage' : 'fixed_amount';
    final title = type == 'coupon_percent' ? 'Coupon -$value%' : 'Coupon ${value}F';

    await _client.from('coupons').insert({
      'code': code,
      'coupon_type': couponType,
      'discount_value': value.toDouble(),
      'title': title,
      'description': 'Gagné à la roue de la fortune',
      'starts_at': DateTime.now().toIso8601String(),
      'expires_at': expiresAt.toIso8601String(),
      'max_total_uses': 1,
      'max_uses_per_user': 1,
      'is_active': true,
      'created_by': userId,
    });

    // Associer le coupon à l'utilisateur
    final couponData = await _client
        .from('coupons')
        .select()
        .eq('code', code)
        .single();

    await _client.from('user_coupons').insert({
      'user_id': userId,
      'coupon_id': couponData['id'],
    });

    return {'code': code, 'expires_at': expiresAt.toIso8601String()};
  }

  // ============================================
  // BOUTIQUE DE POINTS
  // ============================================

  // Récupérer les coupons de l'utilisateur (avec détails)
  static Future<List<CouponModel>> getUserCouponsWithDetails() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];

    try {
      final response = await _client
          .from('user_coupons')
          .select('*, coupons(*)')
          .eq('user_id', userId)
          .eq('is_used', false);

      final coupons = <CouponModel>[];
      for (var item in response as List) {
        if (item['coupons'] != null) {
          coupons.add(CouponModel.fromJson(item['coupons']));
        }
      }
      return coupons;
    } catch (e) {
      return [];
    }
  }

  // Échanger des points contre une récompense
  static Future<Map<String, dynamic>> redeemReward(dynamic reward) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return {'success': false, 'message': 'Non connecté'};
    }

    try {
      final userPoints = await getUserPoints();
      if (userPoints == null || userPoints.availablePoints < reward.pointsCost) {
        return {'success': false, 'message': 'Points insuffisants'};
      }

      // Déduire les points
      await _client.from('user_points').update({
        'available_points': userPoints.availablePoints - reward.pointsCost,
        'used_points': userPoints.usedPoints + reward.pointsCost,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('user_id', userId);

      // Historique
      await _client.from('points_history').insert({
        'user_id': userId,
        'points': -reward.pointsCost,
        'balance_after': userPoints.availablePoints - reward.pointsCost,
        'transaction_type': 'shop_redeem',
        'description': 'Échange: ${reward.title}',
      });

      // Créer le coupon
      String couponType;
      double discountValue;
      String title;

      switch (reward.type) {
        case 'coupon_percent':
          couponType = 'percentage';
          discountValue = reward.value.toDouble();
          title = 'Coupon -${reward.value}%';
          break;
        case 'coupon_fixed':
          couponType = 'fixed_amount';
          discountValue = reward.value.toDouble();
          title = 'Coupon ${reward.value} FCFA';
          break;
        case 'free_shipping':
          couponType = 'free_shipping';
          discountValue = 0;
          title = 'Livraison Gratuite';
          break;
        default:
          return {'success': false, 'message': 'Type de récompense invalide'};
      }

      final code = 'SHOP${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}';
      final expiresAt = DateTime.now().add(const Duration(days: 30));

      await _client.from('coupons').insert({
        'code': code,
        'coupon_type': couponType,
        'discount_value': discountValue,
        'title': title,
        'description': 'Échangé dans la boutique de points',
        'starts_at': DateTime.now().toIso8601String(),
        'expires_at': expiresAt.toIso8601String(),
        'max_total_uses': 1,
        'max_uses_per_user': 1,
        'is_active': true,
        'created_by': userId,
      });

      final couponData = await _client
          .from('coupons')
          .select()
          .eq('code', code)
          .single();

      await _client.from('user_coupons').insert({
        'user_id': userId,
        'coupon_id': couponData['id'],
      });

      return {
        'success': true,
        'coupon_code': code,
        'message': 'Coupon créé avec succès !',
      };
    } catch (e) {
      return {'success': false, 'message': 'Erreur: $e'};
    }
  }
}
