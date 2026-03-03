import 'package:equatable/equatable.dart';
import '../../products/domain/product_model.dart';

class OrderModel extends Equatable {
  final String id;
  final String customerId;
  final String vendorId;
  final List<OrderItem> items;
  final double totalAmount;
  final String status; // pending, confirmed, shipped, delivered, cancelled
  final String paymentMethod;
  final String? paymentTransactionId;
  final bool isPaid;
  final String deliveryType; // direct, pickup_point
  final String? deliveryAddress;
  final String? deliveryPointId;
  final String? trackingNumber;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? deliveredAt;
  final Map<String, dynamic>? metadata;
  
  // Propriétés optionnelles pour les détails client (jointes via query)
  final String? customerName;
  final String? customerEmail;
  final String? customerPhone;

  const OrderModel({
    required this.id,
    required this.customerId,
    required this.vendorId,
    required this.items,
    required this.totalAmount,
    required this.status,
    required this.paymentMethod,
    this.paymentTransactionId,
    this.isPaid = false,
    required this.deliveryType,
    this.deliveryAddress,
    this.deliveryPointId,
    this.trackingNumber,
    required this.createdAt,
    this.updatedAt,
    this.deliveredAt,
    this.metadata,
    this.customerName,
    this.customerEmail,
    this.customerPhone,
  });

  // Getters pour compatibilité avec les pages admin
  String get deliveryMethod => deliveryType;
  double get subtotal => items.fold(0, (sum, item) => sum + (item.price * item.quantity));
  double get deliveryFee => totalAmount - subtotal;

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    // Extraire les infos client si présentes (jointure)
    final customer = json['customer'] as Map<String, dynamic>?;
    
    return OrderModel(
      id: json['id'] as String,
      customerId: json['customer_id'] as String,
      vendorId: json['vendor_id'] as String,
      items: (json['items'] as List<dynamic>)
          .map((e) => OrderItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      totalAmount: (json['total_amount'] as num).toDouble(),
      status: json['status'] as String,
      paymentMethod: json['payment_method'] as String,
      paymentTransactionId: json['payment_transaction_id'] as String?,
      isPaid: json['is_paid'] as bool? ?? false,
      deliveryType: json['delivery_type'] as String,
      deliveryAddress: json['delivery_address'] as String?,
      deliveryPointId: json['delivery_point_id'] as String?,
      trackingNumber: json['tracking_number'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : null,
      deliveredAt: json['delivered_at'] != null
          ? DateTime.parse(json['delivered_at'] as String)
          : null,
      metadata: json['metadata'] as Map<String, dynamic>?,
      customerName: customer?['full_name'] as String? ?? json['customer_name'] as String?,
      customerEmail: customer?['email'] as String? ?? json['customer_email'] as String?,
      customerPhone: customer?['phone'] as String? ?? json['customer_phone'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'customer_id': customerId,
      'vendor_id': vendorId,
      'items': items.map((item) => item.toJson()).toList(),
      'total_amount': totalAmount,
      'status': status,
      'payment_method': paymentMethod,
      'payment_transaction_id': paymentTransactionId,
      'is_paid': isPaid,
      'delivery_type': deliveryType,
      'delivery_address': deliveryAddress,
      'delivery_point_id': deliveryPointId,
      'tracking_number': trackingNumber,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
      'delivered_at': deliveredAt?.toIso8601String(),
      'metadata': metadata,
    };
  }

  @override
  List<Object?> get props => [
        id,
        customerId,
        vendorId,
        items,
        totalAmount,
        status,
        paymentMethod,
        paymentTransactionId,
        isPaid,
        deliveryType,
        deliveryAddress,
        deliveryPointId,
        trackingNumber,
        createdAt,
        updatedAt,
        deliveredAt,
        metadata,
      ];
}

class OrderItem extends Equatable {
  final String productId;
  final String productName;
  final String? imageUrl;
  final int quantity;
  final double unitPrice;
  final List<ProductVariant>? selectedVariants;
  final double totalPrice;

  const OrderItem({
    required this.productId,
    required this.productName,
    this.imageUrl,
    required this.quantity,
    required this.unitPrice,
    this.selectedVariants,
    required this.totalPrice,
  });

  // Alias pour compatibilité
  double get price => unitPrice;

  factory OrderItem.fromJson(Map<String, dynamic> json) {
    return OrderItem(
      productId: json['product_id'] as String,
      productName: json['product_name'] as String,
      imageUrl: json['image_url'] as String?,
      quantity: json['quantity'] as int,
      unitPrice: (json['unit_price'] as num).toDouble(),
      selectedVariants: (json['selected_variants'] as List<dynamic>?)
          ?.map((e) => ProductVariant.fromJson(e as Map<String, dynamic>))
          .toList(),
      totalPrice: (json['total_price'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'product_id': productId,
      'product_name': productName,
      'image_url': imageUrl,
      'quantity': quantity,
      'unit_price': unitPrice,
      'selected_variants':
          selectedVariants?.map((v) => v.toJson()).toList(),
      'total_price': totalPrice,
    };
  }

  @override
  List<Object?> get props => [
        productId,
        productName,
        imageUrl,
        quantity,
        unitPrice,
        selectedVariants,
        totalPrice,
      ];
}
