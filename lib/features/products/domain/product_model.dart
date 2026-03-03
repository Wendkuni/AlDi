import 'package:equatable/equatable.dart';

class ProductModel extends Equatable {
  final String id;
  final String vendorId;
  final String name;
  final String description;
  final double price;
  final String category;
  final String? subCategory;
  final List<String> imageUrls;
  final List<ProductVariant> variants; // Couleurs, tailles, etc.
  final int stockQuantity;
  final bool isAvailable;
  final double? discount;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final int viewCount;
  final double? rating;
  final int reviewCount;
  final Map<String, dynamic>? metadata;

  const ProductModel({
    required this.id,
    required this.vendorId,
    required this.name,
    required this.description,
    required this.price,
    required this.category,
    this.subCategory,
    required this.imageUrls,
    this.variants = const [],
    required this.stockQuantity,
    this.isAvailable = true,
    this.discount,
    required this.createdAt,
    this.updatedAt,
    this.viewCount = 0,
    this.rating,
    this.reviewCount = 0,
    this.metadata,
  });

  // Alias pour compatibilité avec les pages admin
  bool get isActive => isAvailable;

  factory ProductModel.fromJson(Map<String, dynamic> json) {
    return ProductModel(
      id: json['id'] as String,
      vendorId: json['vendor_id'] as String,
      name: json['name'] as String,
      description: json['description'] as String,
      price: (json['price'] as num).toDouble(),
      category: json['category'] as String,
      subCategory: json['sub_category'] as String?,
      imageUrls: (json['image_urls'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
      variants: (json['variants'] as List<dynamic>?)
              ?.map((e) => ProductVariant.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      stockQuantity: json['stock_quantity'] as int,
      isAvailable: json['is_available'] as bool? ?? true,
      discount: json['discount'] != null
          ? (json['discount'] as num).toDouble()
          : null,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : null,
      viewCount: json['view_count'] as int? ?? 0,
      rating: json['rating'] != null ? (json['rating'] as num).toDouble() : null,
      reviewCount: json['review_count'] as int? ?? 0,
      metadata: json['metadata'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'vendor_id': vendorId,
      'name': name,
      'description': description,
      'price': price,
      'category': category,
      'sub_category': subCategory,
      'image_urls': imageUrls,
      'variants': variants.map((v) => v.toJson()).toList(),
      'stock_quantity': stockQuantity,
      'is_available': isAvailable,
      'discount': discount,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
      'view_count': viewCount,
      'rating': rating,
      'review_count': reviewCount,
      'metadata': metadata,
    };
  }

  double get finalPrice {
    if (discount != null && discount! > 0) {
      return price - (price * discount! / 100);
    }
    return price;
  }

  @override
  List<Object?> get props => [
        id,
        vendorId,
        name,
        description,
        price,
        category,
        subCategory,
        imageUrls,
        variants,
        stockQuantity,
        isAvailable,
        discount,
        createdAt,
        updatedAt,
        viewCount,
        rating,
        reviewCount,
        metadata,
      ];
}

class ProductVariant extends Equatable {
  final String name; // Ex: "Couleur", "Taille"
  final String value; // Ex: "Rouge", "42"
  final int? stockQuantity;
  final double? priceModifier;

  const ProductVariant({
    required this.name,
    required this.value,
    this.stockQuantity,
    this.priceModifier,
  });

  // Alias pour compatibilité avec les pages admin
  double? get price => priceModifier;

  factory ProductVariant.fromJson(Map<String, dynamic> json) {
    return ProductVariant(
      name: json['name'] as String,
      value: json['value'] as String,
      stockQuantity: json['stock_quantity'] as int?,
      priceModifier: json['price_modifier'] != null
          ? (json['price_modifier'] as num).toDouble()
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'value': value,
      'stock_quantity': stockQuantity,
      'price_modifier': priceModifier,
    };
  }

  @override
  List<Object?> get props => [name, value, stockQuantity, priceModifier];
}
