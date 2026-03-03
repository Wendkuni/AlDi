import 'package:equatable/equatable.dart';

class GroupPurchaseModel extends Equatable {
  final String id;
  final String productId;
  final String vendorId;
  final String creatorId;
  final double originalPrice;
  final double groupPrice2; // Prix pour 2 personnes
  final double? groupPrice3;
  final double? groupPrice5;
  final double? groupPrice10;
  final int minParticipants;
  final int? maxParticipants;
  final int currentParticipants;
  final DateTime expiresAt;
  final String status; // open, pending, accepted, payment_pending, paid, processing, completed, failed, cancelled
  final String shareCode;
  final String? title;
  final String? description;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final bool autoAccepted; // Si le vendeur a activé l'acceptation automatique

  // Champs de paiement
  final double? totalAmount; // Montant total à collecter
  final double? paidAmount; // Montant déjà payé
  final DateTime? paymentDeadline; // Date limite de paiement

  // Relations jointes
  final Map<String, dynamic>? product;
  final Map<String, dynamic>? vendor;
  final Map<String, dynamic>? creator;
  final List<GroupParticipantModel>? participants;

  const GroupPurchaseModel({
    required this.id,
    required this.productId,
    required this.vendorId,
    required this.creatorId,
    required this.originalPrice,
    required this.groupPrice2,
    this.groupPrice3,
    this.groupPrice5,
    this.groupPrice10,
    required this.minParticipants,
    this.maxParticipants,
    required this.currentParticipants,
    required this.expiresAt,
    required this.status,
    required this.shareCode,
    this.title,
    this.description,
    required this.createdAt,
    this.updatedAt,
    this.autoAccepted = false,
    this.totalAmount,
    this.paidAmount,
    this.paymentDeadline,
    this.product,
    this.vendor,
    this.creator,
    this.participants,
  });

  // Getters utilitaires - Statuts
  bool get isOpen => status == 'open';
  bool get isPending => status == 'pending';
  bool get isAccepted => status == 'accepted';
  bool get isSuccess => status == 'success';
  bool get isPaymentPending => status == 'payment_pending';
  bool get isPaid => status == 'paid';
  bool get isProcessing => status == 'processing';
  bool get isCompleted => status == 'completed';
  bool get isFailed => status == 'failed';
  bool get isCancelled => status == 'cancelled';
  bool get isRefunded => status == 'refunded';
  bool get isExpired => DateTime.now().isAfter(expiresAt);

  /// Le groupe est prêt pour initialiser les paiements
  bool get isReadyToFinalize => isAccepted || isSuccess;
  
  /// Le groupe attend les paiements
  bool get isAwaitingPayment => isPaymentPending;
  
  /// Le groupe est entièrement payé
  bool get isFullyPaid => isPaid || isProcessing || isCompleted;

  bool get canJoin =>
      isOpen &&
      !isExpired &&
      (maxParticipants == null || currentParticipants < maxParticipants!);

  int get participantsNeeded => minParticipants - currentParticipants;
  bool get hasReachedMinimum => currentParticipants >= minParticipants;

  // Getters de paiement
  double get remainingAmount => (totalAmount ?? 0) - (paidAmount ?? 0);
  double get paymentProgress => totalAmount != null && totalAmount! > 0 
      ? (paidAmount ?? 0) / totalAmount! 
      : 0;
  bool get hasPaymentDeadlinePassed => 
      paymentDeadline != null && DateTime.now().isAfter(paymentDeadline!);

  Duration get timeRemaining {
    final now = DateTime.now();
    if (now.isBefore(expiresAt)) {
      return expiresAt.difference(now);
    }
    return Duration.zero;
  }
  
  Duration get paymentTimeRemaining {
    if (paymentDeadline == null) return Duration.zero;
    final now = DateTime.now();
    if (now.isBefore(paymentDeadline!)) {
      return paymentDeadline!.difference(now);
    }
    return Duration.zero;
  }

  // Calcul du prix actuel basé sur le nombre de participants
  double get currentPrice {
    if (groupPrice10 != null && currentParticipants >= 10) return groupPrice10!;
    if (groupPrice5 != null && currentParticipants >= 5) return groupPrice5!;
    if (groupPrice3 != null && currentParticipants >= 3) return groupPrice3!;
    if (currentParticipants >= 2) return groupPrice2;
    return originalPrice;
  }

  // Prochain palier de prix
  double? get nextPriceTarget {
    if (groupPrice10 != null && currentParticipants < 10) return groupPrice10;
    if (groupPrice5 != null && currentParticipants < 5) return groupPrice5;
    if (groupPrice3 != null && currentParticipants < 3) return groupPrice3;
    if (currentParticipants < 2) return groupPrice2;
    return null;
  }

  int? get participantsForNextPrice {
    if (groupPrice10 != null && currentParticipants < 10) return 10;
    if (groupPrice5 != null && currentParticipants < 5) return 5;
    if (groupPrice3 != null && currentParticipants < 3) return 3;
    if (currentParticipants < 2) return 2;
    return null;
  }

  double get savings => originalPrice - currentPrice;
  double get savingsPercentage =>
      originalPrice > 0 ? (savings / originalPrice) * 100 : 0;

  // Infos produit
  String get productName => product?['name'] ?? 'Produit';
  List<String> get productImages =>
      (product?['image_urls'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList() ??
      [];
  String? get productImage =>
      productImages.isNotEmpty ? productImages.first : null;
  String? get productImageUrl => productImage; // Alias pour compatibilité

  // Info créateur
  String get creatorName => creator?['full_name'] ?? 'Utilisateur';

  factory GroupPurchaseModel.fromJson(Map<String, dynamic> json) {
    List<GroupParticipantModel>? participantsList;
    if (json['group_purchase_participants'] != null) {
      participantsList = (json['group_purchase_participants'] as List<dynamic>)
          .map((e) => GroupParticipantModel.fromJson(e as Map<String, dynamic>))
          .toList();
    }

    return GroupPurchaseModel(
      id: json['id'] as String,
      productId: json['product_id'] as String,
      vendorId: json['vendor_id'] as String,
      creatorId: json['creator_id'] as String,
      originalPrice: (json['original_price'] as num).toDouble(),
      groupPrice2: (json['group_price_2'] as num).toDouble(),
      groupPrice3: (json['group_price_3'] as num?)?.toDouble(),
      groupPrice5: (json['group_price_5'] as num?)?.toDouble(),
      groupPrice10: (json['group_price_10'] as num?)?.toDouble(),
      minParticipants: json['min_participants'] as int? ?? 2,
      maxParticipants: json['max_participants'] as int?,
      currentParticipants: json['current_participants'] as int? ?? 1,
      expiresAt: DateTime.parse(json['expires_at'] as String),
      status: json['status'] as String? ?? 'open',
      shareCode: json['share_code'] as String,
      title: json['title'] as String?,
      description: json['description'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : null,
      autoAccepted: json['auto_accepted'] as bool? ?? false,
      totalAmount: (json['total_amount'] as num?)?.toDouble(),
      paidAmount: (json['paid_amount'] as num?)?.toDouble(),
      paymentDeadline: json['payment_deadline'] != null
          ? DateTime.parse(json['payment_deadline'] as String)
          : null,
      product: json['products'] as Map<String, dynamic>?,
      vendor: json['vendor'] as Map<String, dynamic>?,
      creator: json['creator'] as Map<String, dynamic>?,
      participants: participantsList,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'product_id': productId,
      'vendor_id': vendorId,
      'creator_id': creatorId,
      'original_price': originalPrice,
      'group_price_2': groupPrice2,
      'group_price_3': groupPrice3,
      'group_price_5': groupPrice5,
      'group_price_10': groupPrice10,
      'min_participants': minParticipants,
      'max_participants': maxParticipants,
      'expires_at': expiresAt.toIso8601String(),
      'status': status,
      'title': title,
      'description': description,
    };
  }

  @override
  List<Object?> get props => [
    id,
    productId,
    creatorId,
    currentParticipants,
    status,
    shareCode,
    expiresAt,
  ];
}

class GroupParticipantModel extends Equatable {
  final String id;
  final String groupPurchaseId;
  final String userId;
  final DateTime joinedAt;
  final String? orderId;
  final String paymentStatus; // pending, partial, paid, refunded

  // Champs de paiement
  final double? amountToPay;
  final double? amountPaid;
  final String? paidByUserId;
  final String? paymentReference;
  final DateTime? paidAt;

  // Jointure utilisateur
  final Map<String, dynamic>? user;

  const GroupParticipantModel({
    required this.id,
    required this.groupPurchaseId,
    required this.userId,
    required this.joinedAt,
    this.orderId,
    required this.paymentStatus,
    this.amountToPay,
    this.amountPaid,
    this.paidByUserId,
    this.paymentReference,
    this.paidAt,
    this.user,
  });

  String get userName => user?['full_name'] ?? 'Participant';
  String? get userAvatar => user?['avatar_url'];
  
  // Getters de paiement
  double get remainingAmount => (amountToPay ?? 0) - (amountPaid ?? 0);
  bool get isFullyPaid => paymentStatus == 'paid';
  bool get isPartiallyPaid => paymentStatus == 'partial';
  bool get isPaidByOther => paidByUserId != null && paidByUserId != userId;

  factory GroupParticipantModel.fromJson(Map<String, dynamic> json) {
    return GroupParticipantModel(
      id: json['id'] as String,
      groupPurchaseId: json['group_purchase_id'] as String,
      userId: json['user_id'] as String,
      joinedAt: DateTime.parse(json['joined_at'] as String),
      orderId: json['order_id'] as String?,
      paymentStatus: json['payment_status'] as String? ?? 'pending',
      amountToPay: (json['amount_to_pay'] as num?)?.toDouble(),
      amountPaid: (json['amount_paid'] as num?)?.toDouble(),
      paidByUserId: json['paid_by_user_id'] as String?,
      paymentReference: json['payment_reference'] as String?,
      paidAt: json['paid_at'] != null 
          ? DateTime.parse(json['paid_at'] as String) 
          : null,
      user: json['users'] as Map<String, dynamic>?,
    );
  }

  @override
  List<Object?> get props => [id, groupPurchaseId, userId, paymentStatus, amountPaid];
}
