import 'package:equatable/equatable.dart';

class FlashSaleModel extends Equatable {
  final String id;
  final String productId;
  final String vendorId;
  final double originalPrice;
  final double flashPrice;
  final double discountPercentage;
  final int totalStock;
  final int soldCount;
  final int remainingStock;
  final DateTime startsAt;
  final DateTime endsAt;
  final String status; // scheduled, active, ended, sold_out, cancelled
  final int maxPerUser;
  final double minOrderAmount;
  final String? title;
  final String? description;
  final String badgeText;
  final DateTime createdAt;
  final DateTime? updatedAt;
  
  // Relations jointes
  final Map<String, dynamic>? product;
  final Map<String, dynamic>? vendor;

  const FlashSaleModel({
    required this.id,
    required this.productId,
    required this.vendorId,
    required this.originalPrice,
    required this.flashPrice,
    required this.discountPercentage,
    required this.totalStock,
    required this.soldCount,
    required this.remainingStock,
    required this.startsAt,
    required this.endsAt,
    required this.status,
    this.maxPerUser = 1,
    this.minOrderAmount = 0,
    this.title,
    this.description,
    this.badgeText = 'FLASH',
    required this.createdAt,
    this.updatedAt,
    this.product,
    this.vendor,
  });

  // Getters utilitaires
  bool get isActive => status == 'active';
  bool get isScheduled => status == 'scheduled';
  bool get isEnded => status == 'ended' || status == 'sold_out' || status == 'cancelled';
  bool get isSoldOut => status == 'sold_out' || remainingStock <= 0;
  
  double get savings => originalPrice - flashPrice;
  
  Duration get timeRemaining {
    final now = DateTime.now();
    if (now.isBefore(startsAt)) {
      return startsAt.difference(now);
    } else if (now.isBefore(endsAt)) {
      return endsAt.difference(now);
    }
    return Duration.zero;
  }
  
  double get stockPercentage => totalStock > 0 ? (soldCount / totalStock) * 100 : 0;

  // Nom du produit depuis la jointure
  String get productName => product?['name'] ?? 'Produit';
  List<String> get productImages => 
      (product?['image_urls'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];
  String? get productImage => productImages.isNotEmpty ? productImages.first : null;

  factory FlashSaleModel.fromJson(Map<String, dynamic> json) {
    return FlashSaleModel(
      id: json['id'] as String,
      productId: json['product_id'] as String,
      vendorId: json['vendor_id'] as String,
      originalPrice: (json['original_price'] as num).toDouble(),
      flashPrice: (json['flash_price'] as num).toDouble(),
      discountPercentage: (json['discount_percentage'] as num?)?.toDouble() ?? 0,
      totalStock: json['total_stock'] as int? ?? 0,
      soldCount: json['sold_count'] as int? ?? 0,
      remainingStock: json['remaining_stock'] as int? ?? 0,
      startsAt: DateTime.parse(json['starts_at'] as String),
      endsAt: DateTime.parse(json['ends_at'] as String),
      status: json['status'] as String? ?? 'scheduled',
      maxPerUser: json['max_per_user'] as int? ?? 1,
      minOrderAmount: (json['min_order_amount'] as num?)?.toDouble() ?? 0,
      title: json['title'] as String?,
      description: json['description'] as String?,
      badgeText: json['badge_text'] as String? ?? 'FLASH',
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: json['updated_at'] != null 
          ? DateTime.parse(json['updated_at'] as String) 
          : null,
      product: json['products'] as Map<String, dynamic>?,
      vendor: json['users'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'product_id': productId,
      'vendor_id': vendorId,
      'original_price': originalPrice,
      'flash_price': flashPrice,
      'total_stock': totalStock,
      'sold_count': soldCount,
      'starts_at': startsAt.toIso8601String(),
      'ends_at': endsAt.toIso8601String(),
      'status': status,
      'max_per_user': maxPerUser,
      'min_order_amount': minOrderAmount,
      'title': title,
      'description': description,
      'badge_text': badgeText,
    };
  }

  FlashSaleModel copyWith({
    String? id,
    String? productId,
    String? vendorId,
    double? originalPrice,
    double? flashPrice,
    double? discountPercentage,
    int? totalStock,
    int? soldCount,
    int? remainingStock,
    DateTime? startsAt,
    DateTime? endsAt,
    String? status,
    int? maxPerUser,
    double? minOrderAmount,
    String? title,
    String? description,
    String? badgeText,
    DateTime? createdAt,
    DateTime? updatedAt,
    Map<String, dynamic>? product,
    Map<String, dynamic>? vendor,
  }) {
    return FlashSaleModel(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      vendorId: vendorId ?? this.vendorId,
      originalPrice: originalPrice ?? this.originalPrice,
      flashPrice: flashPrice ?? this.flashPrice,
      discountPercentage: discountPercentage ?? this.discountPercentage,
      totalStock: totalStock ?? this.totalStock,
      soldCount: soldCount ?? this.soldCount,
      remainingStock: remainingStock ?? this.remainingStock,
      startsAt: startsAt ?? this.startsAt,
      endsAt: endsAt ?? this.endsAt,
      status: status ?? this.status,
      maxPerUser: maxPerUser ?? this.maxPerUser,
      minOrderAmount: minOrderAmount ?? this.minOrderAmount,
      title: title ?? this.title,
      description: description ?? this.description,
      badgeText: badgeText ?? this.badgeText,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      product: product ?? this.product,
      vendor: vendor ?? this.vendor,
    );
  }

  @override
  List<Object?> get props => [
        id, productId, vendorId, originalPrice, flashPrice, 
        totalStock, soldCount, startsAt, endsAt, status
      ];
}
