import '../../../core/services/supabase_service.dart';
import '../domain/referral_model.dart';

class ReferralService {
  static final _client = SupabaseService.client;

  // Récupérer le code de parrainage de l'utilisateur
  static Future<ReferralCodeModel?> getMyReferralCode() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;

    final response = await _client
        .from('referral_codes')
        .select()
        .eq('user_id', userId)
        .maybeSingle();

    if (response != null) {
      return ReferralCodeModel.fromJson(response);
    }

    // Créer automatiquement un code si inexistant
    return await _createReferralCode(userId);
  }

  // Créer un code de parrainage
  static Future<ReferralCodeModel?> _createReferralCode(String userId) async {
    try {
      // Générer un code unique
      final code = 'ALDI-${userId.substring(0, 6).toUpperCase()}';
      
      final response = await _client.from('referral_codes').insert({
        'user_id': userId,
        'code': code,
        'referrer_reward_points': 500,
        'referee_reward_points': 200,
      }).select().single();

      return ReferralCodeModel.fromJson(response);
    } catch (e) {
      // Si le code existe déjà (collision), essayer avec un suffixe aléatoire
      try {
        final randomSuffix = DateTime.now().millisecondsSinceEpoch.toString().substring(8);
        final code = 'YK-${userId.substring(0, 4).toUpperCase()}$randomSuffix';
        
        final response = await _client.from('referral_codes').insert({
          'user_id': userId,
          'code': code,
          'referrer_reward_points': 500,
          'referee_reward_points': 200,
        }).select().single();

        return ReferralCodeModel.fromJson(response);
      } catch (e2) {
        print('Erreur création code parrainage: $e2');
        return null;
      }
    }
  }

  // Appliquer un code de parrainage (pour les nouveaux utilisateurs)
  static Future<Map<String, dynamic>> applyReferralCode(String code) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return {'success': false, 'message': 'Utilisateur non connecté'};
    }

    try {
      // Chercher le code
      final referralCode = await _client
          .from('referral_codes')
          .select()
          .eq('code', code.toUpperCase())
          .eq('is_active', true)
          .maybeSingle();

      if (referralCode == null) {
        return {'success': false, 'message': 'Code de parrainage invalide'};
      }

      final codeModel = ReferralCodeModel.fromJson(referralCode);

      // Vérifier que l'utilisateur ne se parraine pas lui-même
      if (codeModel.userId == userId) {
        return {'success': false, 'message': 'Vous ne pouvez pas utiliser votre propre code'};
      }

      // Vérifier les limites
      if (codeModel.hasReachedLimit) {
        return {'success': false, 'message': 'Ce code a atteint sa limite d\'utilisation'};
      }

      if (!codeModel.isValid) {
        return {'success': false, 'message': 'Ce code n\'est plus valide'};
      }

      // Vérifier si déjà parrainé
      final existingReferral = await _client
          .from('referrals')
          .select()
          .eq('referee_id', userId)
          .maybeSingle();

      if (existingReferral != null) {
        return {'success': false, 'message': 'Vous avez déjà été parrainé'};
      }

      // Créer le parrainage
      await _client.from('referrals').insert({
        'referrer_id': codeModel.userId,
        'referee_id': userId,
        'referral_code_id': codeModel.id,
        'status': 'pending',
        'referee_points_awarded': codeModel.refereeRewardPoints,
      });

      // Mettre à jour le compteur
      await _client
          .from('referral_codes')
          .update({'total_uses': codeModel.totalUses + 1})
          .eq('id', codeModel.id);

      // Donner les points de bienvenue au filleul
      await _client.from('user_points').upsert({
        'user_id': userId,
        'total_points': codeModel.refereeRewardPoints,
        'available_points': codeModel.refereeRewardPoints,
      });

      // Historique des points
      await _client.from('points_history').insert({
        'user_id': userId,
        'points': codeModel.refereeRewardPoints,
        'balance_after': codeModel.refereeRewardPoints,
        'transaction_type': 'welcome_bonus',
        'reference_id': codeModel.id,
        'description': 'Bonus de bienvenue - Code parrainage utilisé',
      });

      return {
        'success': true,
        'points_earned': codeModel.refereeRewardPoints,
        'message': 'Bienvenue ! Vous avez reçu ${codeModel.refereeRewardPoints} points de bienvenue',
      };
    } catch (e) {
      if (e.toString().contains('duplicate')) {
        return {'success': false, 'message': 'Vous avez déjà été parrainé'};
      }
      return {'success': false, 'message': 'Erreur: ${e.toString()}'};
    }
  }

  // Récupérer la liste des filleuls
  static Future<List<ReferralModel>> getMyReferrals() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];

    final response = await _client
        .from('referrals')
        .select('*, referee:users!referee_id(id, full_name, avatar_url)')
        .eq('referrer_id', userId)
        .order('created_at', ascending: false);

    return (response as List)
        .map((json) => ReferralModel.fromJson(json))
        .toList();
  }

  // Récupérer les statistiques de parrainage
  static Future<Map<String, dynamic>> getReferralStats() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return {
        'total_referrals': 0,
        'successful_referrals': 0,
        'pending_referrals': 0,
        'total_points_earned': 0,
      };
    }

    try {
      final referrals = await _client
          .from('referrals')
          .select()
          .eq('referrer_id', userId);

      final referralCode = await getMyReferralCode();

      int total = (referrals as List).length;
      int successful = referrals.where((r) => 
          r['status'] == 'completed' || r['status'] == 'rewarded'
      ).length;
      int pending = referrals.where((r) => r['status'] == 'pending').length;
      int pointsEarned = referrals.fold<int>(0, (sum, r) => 
          sum + (r['referrer_points_awarded'] as int? ?? 0)
      );

      return {
        'total_referrals': total,
        'successful_referrals': successful,
        'pending_referrals': pending,
        'total_points_earned': pointsEarned,
        'referral_code': referralCode?.code ?? '',
        'reward_per_referral': referralCode?.referrerRewardPoints ?? 500,
      };
    } catch (e) {
      return {
        'total_referrals': 0,
        'successful_referrals': 0,
        'pending_referrals': 0,
        'total_points_earned': 0,
      };
    }
  }

  // Générer le message de partage WhatsApp
  static String generateWhatsAppMessage(String referralCode) {
    return '''🎁 *Rejoins AlDi et reçois 200 points de bienvenue !*

Je t'invite sur AlDi, la meilleure app de shopping au Burkina Faso 🇧🇫

✨ Des milliers de produits
🚚 Livraison rapide à Ouagadougou
💰 Les meilleurs prix

📱 Télécharge l'app et utilise mon code de parrainage pour recevoir tes points:

👉 *$referralCode*

https://aldi.app/download''';
  }

  // Générer le message générique de partage
  static String generateShareMessage(String referralCode) {
    return '''🎁 Rejoins AlDi et reçois 200 points de bienvenue !

Je t'invite sur AlDi, la meilleure app de shopping au Burkina Faso 🇧🇫

📱 Utilise mon code: $referralCode

https://aldi.app/download''';
  }

  // Générer le message SMS
  static String generateSMSMessage(String referralCode) {
    return 'Rejoins AlDi! Utilise mon code $referralCode pour recevoir 200 points de bienvenue. Télécharge: aldi.app';
  }

  // Vérifier si l'utilisateur a été parrainé
  static Future<bool> hasBeenReferred() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return false;

    final referral = await _client
        .from('referrals')
        .select()
        .eq('referee_id', userId)
        .maybeSingle();

    return referral != null;
  }

  // Récupérer le parrain de l'utilisateur
  static Future<ReferralModel?> getMyReferrer() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;

    final response = await _client
        .from('referrals')
        .select('*, referrer:users!referrer_id(id, full_name, avatar_url)')
        .eq('referee_id', userId)
        .maybeSingle();

    if (response == null) return null;
    return ReferralModel.fromJson(response);
  }
}
