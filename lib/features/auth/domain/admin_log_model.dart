import 'package:equatable/equatable.dart';

class AdminLogModel extends Equatable {
  final String id;
  final String adminId;
  final String action; // login, logout, create_user, delete_product, etc.
  final String category; // auth, users, products, orders, etc.
  final String? targetType; // user, product, order, etc.
  final String? targetId;
  final Map<String, dynamic>? changes; // Détails des modifications
  final String? ipAddress;
  final String? userAgent;
  final DateTime createdAt;
  final String? description;

  const AdminLogModel({
    required this.id,
    required this.adminId,
    required this.action,
    required this.category,
    this.targetType,
    this.targetId,
    this.changes,
    this.ipAddress,
    this.userAgent,
    required this.createdAt,
    this.description,
  });

  factory AdminLogModel.fromJson(Map<String, dynamic> json) {
    return AdminLogModel(
      id: json['id'] as String,
      adminId: json['admin_id'] as String,
      action: json['action'] as String,
      category: json['category'] as String,
      targetType: json['target_type'] as String?,
      targetId: json['target_id'] as String?,
      changes: json['changes'] as Map<String, dynamic>?,
      ipAddress: json['ip_address'] as String?,
      userAgent: json['user_agent'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      description: json['description'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'admin_id': adminId,
      'action': action,
      'category': category,
      'target_type': targetType,
      'target_id': targetId,
      'changes': changes,
      'ip_address': ipAddress,
      'user_agent': userAgent,
      'created_at': createdAt.toIso8601String(),
      'description': description,
    };
  }

  @override
  List<Object?> get props => [
        id,
        adminId,
        action,
        category,
        targetType,
        targetId,
        changes,
        ipAddress,
        userAgent,
        createdAt,
        description,
      ];
}

class AdminSessionModel extends Equatable {
  final String id;
  final String adminId;
  final String adminEmail;
  final String adminName;
  final DateTime loginAt;
  final DateTime? logoutAt;
  final String? ipAddress;
  final String? userAgent;
  final bool isActive;

  const AdminSessionModel({
    required this.id,
    required this.adminId,
    required this.adminEmail,
    required this.adminName,
    required this.loginAt,
    this.logoutAt,
    this.ipAddress,
    this.userAgent,
    this.isActive = true,
  });

  factory AdminSessionModel.fromJson(Map<String, dynamic> json) {
    return AdminSessionModel(
      id: json['id'] as String,
      adminId: json['admin_id'] as String,
      adminEmail: json['admin_email'] as String,
      adminName: json['admin_name'] as String,
      loginAt: DateTime.parse(json['login_at'] as String),
      logoutAt: json['logout_at'] != null
          ? DateTime.parse(json['logout_at'] as String)
          : null,
      ipAddress: json['ip_address'] as String?,
      userAgent: json['user_agent'] as String?,
      isActive: json['is_active'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'admin_id': adminId,
      'admin_email': adminEmail,
      'admin_name': adminName,
      'login_at': loginAt.toIso8601String(),
      'logout_at': logoutAt?.toIso8601String(),
      'ip_address': ipAddress,
      'user_agent': userAgent,
      'is_active': isActive,
    };
  }

  Duration get sessionDuration {
    final end = logoutAt ?? DateTime.now();
    return end.difference(loginAt);
  }

  @override
  List<Object?> get props => [
        id,
        adminId,
        adminEmail,
        adminName,
        loginAt,
        logoutAt,
        ipAddress,
        userAgent,
        isActive,
      ];
}
