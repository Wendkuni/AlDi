import 'package:equatable/equatable.dart';

class PaymentModel extends Equatable {
  final String id;
  final String orderId;
  final String userId;
  final double amount;
  final String paymentMethod; // Orange Money, Moov Money, etc.
  final String status; // pending, completed, failed
  final String? transactionId;
  final String? phoneNumber;
  final DateTime createdAt;
  final DateTime? completedAt;
  final DateTime? verifiedAt;
  final DateTime? refundedAt;
  final Map<String, dynamic>? metadata;

  const PaymentModel({
    required this.id,
    required this.orderId,
    required this.userId,
    required this.amount,
    required this.paymentMethod,
    required this.status,
    this.transactionId,
    this.phoneNumber,
    required this.createdAt,
    this.completedAt,
    this.verifiedAt,
    this.refundedAt,
    this.metadata,
  });

  factory PaymentModel.fromJson(Map<String, dynamic> json) {
    return PaymentModel(
      id: json['id'] as String,
      orderId: json['order_id'] as String,
      userId: json['user_id'] as String,
      amount: (json['amount'] as num).toDouble(),
      paymentMethod: json['payment_method'] as String,
      status: json['status'] as String,
      transactionId: json['transaction_id'] as String?,
      phoneNumber: json['phone_number'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      completedAt: json['completed_at'] != null
          ? DateTime.parse(json['completed_at'] as String)
          : null,
      verifiedAt: json['verified_at'] != null
          ? DateTime.parse(json['verified_at'] as String)
          : null,
      refundedAt: json['refunded_at'] != null
          ? DateTime.parse(json['refunded_at'] as String)
          : null,
      metadata: json['metadata'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'order_id': orderId,
      'user_id': userId,
      'amount': amount,
      'payment_method': paymentMethod,
      'status': status,
      'transaction_id': transactionId,
      'phone_number': phoneNumber,
      'created_at': createdAt.toIso8601String(),
      'completed_at': completedAt?.toIso8601String(),
      'verified_at': verifiedAt?.toIso8601String(),
      'refunded_at': refundedAt?.toIso8601String(),
      'metadata': metadata,
    };
  }

  @override
  List<Object?> get props => [
        id,
        orderId,
        userId,
        amount,
        paymentMethod,
        status,
        transactionId,
        phoneNumber,
        createdAt,
        completedAt,
        verifiedAt,
        refundedAt,
        metadata,
      ];
}
