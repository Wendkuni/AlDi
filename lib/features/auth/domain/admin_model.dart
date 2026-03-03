import 'package:equatable/equatable.dart';

class AdminModel extends Equatable {
  final String id;
  final String email;
  final String fullName;
  final String role; // super_admin, admin, moderator
  final String? avatarUrl;
  final bool isActive;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? lastLoginAt;
  final String? createdBy; // ID de l'admin qui a créé ce compte
  final Map<String, dynamic>? permissions;
  final Map<String, dynamic>? metadata;

  const AdminModel({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    this.avatarUrl,
    this.isActive = true,
    required this.createdAt,
    this.updatedAt,
    this.lastLoginAt,
    this.createdBy,
    this.permissions,
    this.metadata,
  });

  factory AdminModel.fromJson(Map<String, dynamic> json) {
    return AdminModel(
      id: json['id'] as String,
      email: json['email'] as String,
      fullName: json['full_name'] as String,
      role: json['role'] as String,
      avatarUrl: json['avatar_url'] as String?,
      isActive: json['is_active'] as bool? ?? true,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : null,
      lastLoginAt: json['last_login_at'] != null
          ? DateTime.parse(json['last_login_at'] as String)
          : null,
      createdBy: json['created_by'] as String?,
      permissions: json['permissions'] as Map<String, dynamic>?,
      metadata: json['metadata'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'email': email,
      'full_name': fullName,
      'role': role,
      'avatar_url': avatarUrl,
      'is_active': isActive,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
      'last_login_at': lastLoginAt?.toIso8601String(),
      'created_by': createdBy,
      'permissions': permissions,
      'metadata': metadata,
    };
  }

  AdminModel copyWith({
    String? id,
    String? email,
    String? fullName,
    String? role,
    String? avatarUrl,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? lastLoginAt,
    String? createdBy,
    Map<String, dynamic>? permissions,
    Map<String, dynamic>? metadata,
  }) {
    return AdminModel(
      id: id ?? this.id,
      email: email ?? this.email,
      fullName: fullName ?? this.fullName,
      role: role ?? this.role,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastLoginAt: lastLoginAt ?? this.lastLoginAt,
      createdBy: createdBy ?? this.createdBy,
      permissions: permissions ?? this.permissions,
      metadata: metadata ?? this.metadata,
    );
  }

  bool get isSuperAdmin => role == 'super_admin';
  bool get canCreateAdmins => role == 'super_admin';
  bool get canDeleteAdmins => role == 'super_admin';

  @override
  List<Object?> get props => [
        id,
        email,
        fullName,
        role,
        avatarUrl,
        isActive,
        createdAt,
        updatedAt,
        lastLoginAt,
        createdBy,
        permissions,
        metadata,
      ];
}
