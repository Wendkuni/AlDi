import 'package:equatable/equatable.dart';

class CouponModel extends Equatable {
  final String id;
  final String code;
  final String couponType; // percentage, fixed_amount, free_shipping, points_multiplier
  final double discountValue;
  final double? maxDiscount;
  final double minOrderAmount;
  final String? vendorId;
  final String? category;
  final List<String>? productIds;
  final int totalUses;
  final int? maxTotalUses;
  final int maxUsesPerUser;
  final DateTime startsAt;
  final DateTime? expiresAt;
  final bool isActive;
  final String title;
  final String? description;
  final String? terms;
  final String badgeColor;
  final String? createdBy;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const CouponModel({
    required this.id,
    required this.code,
    required this.couponType,
    required this.discountValue,
    this.maxDiscount,
    this.minOrderAmount = 0,
    this.vendorId,
    this.category,
    this.productIds,
    this.totalUses = 0,
    this.maxTotalUses,
    this.maxUsesPerUser = 1,
    required this.startsAt,
    this.expiresAt,
    this.isActive = true,
    required this.title,
    this.description,
    this.terms,
    this.badgeColor = '#FF6B00',
    this.createdBy,
    required this.createdAt,
    this.updatedAt,
  });

  // Getters utilitaires
  bool get isValid {
    final now = DateTime.now();
    return isActive && 
           now.isAfter(startsAt) && 
           (expiresAt == null || now.isBefore(expiresAt!)) &&
           (maxTotalUses == null || totalUses < maxTotalUses!);
  }

  bool get isExpired => expiresAt != null && DateTime.now().isAfter(expiresAt!);
  bool get hasReachedLimit => maxTotalUses != null && totalUses >= maxTotalUses!;

  String get discountText {
    switch (couponType) {
      case 'percentage':
        return '-${discountValue.toInt()}%';
      case 'fixed_amount':
        return '-${discountValue.toInt()} FCFA';
      case 'free_shipping':
        return 'Livraison gratuite';
      case 'points_multiplier':
        return 'x${discountValue.toInt()} points';
      default:
        return discountValue.toString();
    }
  }

  String get typeLabel {
    switch (couponType) {
      case 'percentage':
        return 'Réduction %';
      case 'fixed_amount':
        return 'Montant fixe';
      case 'free_shipping':
        return 'Livraison';
      case 'points_multiplier':
        return 'Points bonus';
      default:
        return couponType;
    }
  }

  // Calculer la réduction pour un montant donné
  double calculateDiscount(double orderAmount) {
    if (orderAmount < minOrderAmount) return 0;
    
    switch (couponType) {
      case 'percentage':
        double discount = orderAmount * (discountValue / 100);
        if (maxDiscount != null && discount > maxDiscount!) {
          return maxDiscount!;
        }
        return discount;
      case 'fixed_amount':
        return discountValue;
      case 'free_shipping':
        return discountValue; // Valeur de livraison
      default:
        return 0;
    }
  }

  factory CouponModel.fromJson(Map<String, dynamic> json) {
    return CouponModel(
      id: json['id'] as String,
      code: json['code'] as String,
      couponType: json['coupon_type'] as String,
      discountValue: (json['discount_value'] as num).toDouble(),
      maxDiscount: (json['max_discount'] as num?)?.toDouble(),
      minOrderAmount: (json['min_order_amount'] as num?)?.toDouble() ?? 0,
      vendorId: json['vendor_id'] as String?,
      category: json['category'] as String?,
      productIds: (json['product_ids'] as List<dynamic>?)?.map((e) => e.toString()).toList(),
      totalUses: json['total_uses'] as int? ?? 0,
      maxTotalUses: json['max_total_uses'] as int?,
      maxUsesPerUser: json['max_uses_per_user'] as int? ?? 1,
      startsAt: DateTime.parse(json['starts_at'] as String),
      expiresAt: json['expires_at'] != null 
          ? DateTime.parse(json['expires_at'] as String) 
          : null,
      isActive: json['is_active'] as bool? ?? true,
      title: json['title'] as String,
      description: json['description'] as String?,
      terms: json['terms'] as String?,
      badgeColor: json['badge_color'] as String? ?? '#FF6B00',
      createdBy: json['created_by'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: json['updated_at'] != null 
          ? DateTime.parse(json['updated_at'] as String) 
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'code': code,
      'coupon_type': couponType,
      'discount_value': discountValue,
      'max_discount': maxDiscount,
      'min_order_amount': minOrderAmount,
      'vendor_id': vendorId,
      'category': category,
      'product_ids': productIds,
      'max_total_uses': maxTotalUses,
      'max_uses_per_user': maxUsesPerUser,
      'starts_at': startsAt.toIso8601String(),
      'expires_at': expiresAt?.toIso8601String(),
      'is_active': isActive,
      'title': title,
      'description': description,
      'terms': terms,
      'badge_color': badgeColor,
      'created_by': createdBy,
    };
  }

  @override
  List<Object?> get props => [id, code, couponType, discountValue, isActive];
}

class UserCouponModel extends Equatable {
  final String id;
  final String userId;
  final String couponId;
  final DateTime collectedAt;
  final DateTime? usedAt;
  final bool isUsed;
  
  // Jointure
  final CouponModel? coupon;

  const UserCouponModel({
    required this.id,
    required this.userId,
    required this.couponId,
    required this.collectedAt,
    this.usedAt,
    this.isUsed = false,
    this.coupon,
  });

  factory UserCouponModel.fromJson(Map<String, dynamic> json) {
    return UserCouponModel(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      couponId: json['coupon_id'] as String,
      collectedAt: DateTime.parse(json['collected_at'] as String),
      usedAt: json['used_at'] != null 
          ? DateTime.parse(json['used_at'] as String) 
          : null,
      isUsed: json['is_used'] as bool? ?? false,
      coupon: json['coupons'] != null 
          ? CouponModel.fromJson(json['coupons'] as Map<String, dynamic>) 
          : null,
    );
  }

  @override
  List<Object?> get props => [id, userId, couponId, isUsed];
}
