import 'package:equatable/equatable.dart';

class UserModel extends Equatable {
  final String id;
  final String email;
  final String? phone;
  final String fullName;
  final String userType; // customer, vendor, premium_vendor
  final String? avatarUrl;
  final String? address;
  final String? city;
  final String? region;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final bool isActive;
  final bool? isBanned;
  final Map<String, dynamic>? metadata;
  
  // Propriétés vendor optionnelles
  final String? storeName;
  final String? storeDescription;

  const UserModel({
    required this.id,
    required this.email,
    this.phone,
    required this.fullName,
    required this.userType,
    this.avatarUrl,
    this.address,
    this.city,
    this.region,
    required this.createdAt,
    this.updatedAt,
    this.isActive = true,
    this.isBanned = false,
    this.metadata,
    this.storeName,
    this.storeDescription,
  });

  // Alias pour compatibilité
  String? get profileImageUrl => avatarUrl;

  factory UserModel.fromJson(Map<String, dynamic> json) {
    // Récupérer les infos vendor si disponibles (jointure)
    final vendor = json['vendor'] as Map<String, dynamic>?;
    
    return UserModel(
      id: json['id'] as String,
      email: json['email'] as String,
      phone: json['phone'] as String?,
      fullName: json['full_name'] as String,
      userType: json['user_type'] as String,
      avatarUrl: json['avatar_url'] as String?,
      address: json['address'] as String?,
      city: json['city'] as String?,
      region: json['region'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : null,
      isActive: json['is_active'] as bool? ?? true,
      isBanned: json['is_banned'] as bool? ?? false,
      metadata: json['metadata'] as Map<String, dynamic>?,
      storeName: vendor?['shop_name'] as String? ?? json['store_name'] as String?,
      storeDescription: vendor?['description'] as String? ?? json['store_description'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'email': email,
      'phone': phone,
      'full_name': fullName,
      'user_type': userType,
      'avatar_url': avatarUrl,
      'address': address,
      'city': city,
      'region': region,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
      'is_active': isActive,
      'is_banned': isBanned,
      'metadata': metadata,
    };
  }

  UserModel copyWith({
    String? id,
    String? email,
    String? phone,
    String? fullName,
    String? userType,
    String? avatarUrl,
    String? address,
    String? city,
    String? region,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isActive,
    bool? isBanned,
    Map<String, dynamic>? metadata,
  }) {
    return UserModel(
      id: id ?? this.id,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      fullName: fullName ?? this.fullName,
      userType: userType ?? this.userType,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      address: address ?? this.address,
      city: city ?? this.city,
      region: region ?? this.region,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isActive: isActive ?? this.isActive,
      isBanned: isBanned ?? this.isBanned,
      metadata: metadata ?? this.metadata,
    );
  }

  @override
  List<Object?> get props => [
        id,
        email,
        phone,
        fullName,
        userType,
        avatarUrl,
        address,
        city,
        region,
        createdAt,
        updatedAt,
        isActive,
        isBanned,
        metadata,
      ];
}
