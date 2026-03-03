import 'package:equatable/equatable.dart';

class ReferralCodeModel extends Equatable {
  final String id;
  final String userId;
  final String code;
  final int referrerRewardPoints;
  final int refereeRewardPoints;
  final double referrerRewardFcfa;
  final String? refereeCouponId;
  final int totalUses;
  final int successfulReferrals;
  final int? maxUses;
  final bool isActive;
  final DateTime? expiresAt;
  final DateTime createdAt;

  const ReferralCodeModel({
    required this.id,
    required this.userId,
    required this.code,
    this.referrerRewardPoints = 500,
    this.refereeRewardPoints = 200,
    this.referrerRewardFcfa = 0,
    this.refereeCouponId,
    this.totalUses = 0,
    this.successfulReferrals = 0,
    this.maxUses,
    this.isActive = true,
    this.expiresAt,
    required this.createdAt,
  });

  bool get isValid => isActive && (expiresAt == null || DateTime.now().isBefore(expiresAt!));
  bool get hasReachedLimit => maxUses != null && totalUses >= maxUses!;
  int get remainingUses => maxUses != null ? maxUses! - totalUses : -1; // -1 = illimité

  factory ReferralCodeModel.fromJson(Map<String, dynamic> json) {
    return ReferralCodeModel(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      code: json['code'] as String,
      referrerRewardPoints: json['referrer_reward_points'] as int? ?? 500,
      refereeRewardPoints: json['referee_reward_points'] as int? ?? 200,
      referrerRewardFcfa: (json['referrer_reward_fcfa'] as num?)?.toDouble() ?? 0,
      refereeCouponId: json['referee_coupon_id'] as String?,
      totalUses: json['total_uses'] as int? ?? 0,
      successfulReferrals: json['successful_referrals'] as int? ?? 0,
      maxUses: json['max_uses'] as int?,
      isActive: json['is_active'] as bool? ?? true,
      expiresAt: json['expires_at'] != null 
          ? DateTime.parse(json['expires_at'] as String) 
          : null,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      'code': code,
      'referrer_reward_points': referrerRewardPoints,
      'referee_reward_points': refereeRewardPoints,
      'referrer_reward_fcfa': referrerRewardFcfa,
      'referee_coupon_id': refereeCouponId,
      'max_uses': maxUses,
      'is_active': isActive,
      'expires_at': expiresAt?.toIso8601String(),
    };
  }

  @override
  List<Object?> get props => [id, userId, code, totalUses, isActive];
}

class ReferralModel extends Equatable {
  final String id;
  final String referrerId;
  final String refereeId;
  final String referralCodeId;
  final String status; // pending, completed, rewarded, cancelled
  final bool refereeFirstPurchase;
  final DateTime? refereeFirstPurchaseDate;
  final double? refereeFirstPurchaseAmount;
  final int referrerPointsAwarded;
  final int refereePointsAwarded;
  final DateTime createdAt;
  final DateTime? completedAt;
  
  // Jointures
  final Map<String, dynamic>? referrer;
  final Map<String, dynamic>? referee;

  const ReferralModel({
    required this.id,
    required this.referrerId,
    required this.refereeId,
    required this.referralCodeId,
    required this.status,
    this.refereeFirstPurchase = false,
    this.refereeFirstPurchaseDate,
    this.refereeFirstPurchaseAmount,
    this.referrerPointsAwarded = 0,
    this.refereePointsAwarded = 0,
    required this.createdAt,
    this.completedAt,
    this.referrer,
    this.referee,
  });

  bool get isPending => status == 'pending';
  bool get isCompleted => status == 'completed' || status == 'rewarded';
  
  String get referrerName => referrer?['full_name'] ?? 'Parrain';
  String get refereeName => referee?['full_name'] ?? 'Filleul';
  String? get referrerAvatar => referrer?['avatar_url'];
  String? get refereeAvatar => referee?['avatar_url'];

  String get statusLabel {
    switch (status) {
      case 'pending':
        return 'En attente du premier achat';
      case 'completed':
        return 'Complété';
      case 'rewarded':
        return 'Récompensé';
      case 'cancelled':
        return 'Annulé';
      default:
        return status;
    }
  }

  factory ReferralModel.fromJson(Map<String, dynamic> json) {
    return ReferralModel(
      id: json['id'] as String,
      referrerId: json['referrer_id'] as String,
      refereeId: json['referee_id'] as String,
      referralCodeId: json['referral_code_id'] as String,
      status: json['status'] as String? ?? 'pending',
      refereeFirstPurchase: json['referee_first_purchase'] as bool? ?? false,
      refereeFirstPurchaseDate: json['referee_first_purchase_date'] != null 
          ? DateTime.parse(json['referee_first_purchase_date'] as String) 
          : null,
      refereeFirstPurchaseAmount: (json['referee_first_purchase_amount'] as num?)?.toDouble(),
      referrerPointsAwarded: json['referrer_points_awarded'] as int? ?? 0,
      refereePointsAwarded: json['referee_points_awarded'] as int? ?? 0,
      createdAt: DateTime.parse(json['created_at'] as String),
      completedAt: json['completed_at'] != null 
          ? DateTime.parse(json['completed_at'] as String) 
          : null,
      referrer: json['referrer'] as Map<String, dynamic>?,
      referee: json['referee'] as Map<String, dynamic>?,
    );
  }

  @override
  List<Object?> get props => [id, referrerId, refereeId, status];
}
