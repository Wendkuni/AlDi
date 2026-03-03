import 'package:equatable/equatable.dart';

class UserPointsModel extends Equatable {
  final String id;
  final String userId;
  final int totalPoints;
  final int availablePoints;
  final int usedPoints;
  final String loyaltyLevel; // bronze, silver, gold, platinum, diamond
  final int totalCheckins;
  final int currentStreak;
  final int longestStreak;
  final DateTime? lastCheckinDate;
  final int totalReferrals;
  final int successfulReferrals;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const UserPointsModel({
    required this.id,
    required this.userId,
    required this.totalPoints,
    required this.availablePoints,
    required this.usedPoints,
    required this.loyaltyLevel,
    required this.totalCheckins,
    required this.currentStreak,
    required this.longestStreak,
    this.lastCheckinDate,
    required this.totalReferrals,
    required this.successfulReferrals,
    required this.createdAt,
    this.updatedAt,
  });

  // Getters utilitaires
  bool get canCheckinToday {
    if (lastCheckinDate == null) return true;
    final today = DateTime.now();
    return lastCheckinDate!.day != today.day ||
           lastCheckinDate!.month != today.month ||
           lastCheckinDate!.year != today.year;
  }

  // Points nécessaires pour le prochain niveau
  int get pointsToNextLevel {
    switch (loyaltyLevel) {
      case 'bronze':
        return 1000 - totalPoints;
      case 'silver':
        return 5000 - totalPoints;
      case 'gold':
        return 15000 - totalPoints;
      case 'platinum':
        return 50000 - totalPoints;
      default:
        return 0;
    }
  }

  String get nextLevel {
    switch (loyaltyLevel) {
      case 'bronze':
        return 'silver';
      case 'silver':
        return 'gold';
      case 'gold':
        return 'platinum';
      case 'platinum':
        return 'diamond';
      default:
        return 'diamond';
    }
  }

  double get levelProgress {
    int currentMin, currentMax;
    switch (loyaltyLevel) {
      case 'bronze':
        currentMin = 0;
        currentMax = 1000;
        break;
      case 'silver':
        currentMin = 1000;
        currentMax = 5000;
        break;
      case 'gold':
        currentMin = 5000;
        currentMax = 15000;
        break;
      case 'platinum':
        currentMin = 15000;
        currentMax = 50000;
        break;
      default:
        return 1.0;
    }
    return (totalPoints - currentMin) / (currentMax - currentMin);
  }

  // Avantages du niveau
  String get levelBenefits {
    switch (loyaltyLevel) {
      case 'bronze':
        return 'Check-in +10 pts';
      case 'silver':
        return 'Check-in +15 pts, -5% livraison';
      case 'gold':
        return 'Check-in +20 pts, -10% livraison, accès ventes flash anticipées';
      case 'platinum':
        return 'Check-in +30 pts, livraison gratuite, support prioritaire';
      case 'diamond':
        return 'Check-in +50 pts, tous avantages + cadeaux exclusifs';
      default:
        return '';
    }
  }

  factory UserPointsModel.fromJson(Map<String, dynamic> json) {
    return UserPointsModel(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      totalPoints: json['total_points'] as int? ?? 0,
      availablePoints: json['available_points'] as int? ?? 0,
      usedPoints: json['used_points'] as int? ?? 0,
      loyaltyLevel: json['loyalty_level'] as String? ?? 'bronze',
      totalCheckins: json['total_checkins'] as int? ?? 0,
      currentStreak: json['current_streak'] as int? ?? 0,
      longestStreak: json['longest_streak'] as int? ?? 0,
      lastCheckinDate: json['last_checkin_date'] != null 
          ? DateTime.parse(json['last_checkin_date'] as String) 
          : null,
      totalReferrals: json['total_referrals'] as int? ?? 0,
      successfulReferrals: json['successful_referrals'] as int? ?? 0,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: json['updated_at'] != null 
          ? DateTime.parse(json['updated_at'] as String) 
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'total_points': totalPoints,
      'available_points': availablePoints,
      'used_points': usedPoints,
      'loyalty_level': loyaltyLevel,
      'total_checkins': totalCheckins,
      'current_streak': currentStreak,
      'longest_streak': longestStreak,
      'last_checkin_date': lastCheckinDate?.toIso8601String(),
      'total_referrals': totalReferrals,
      'successful_referrals': successfulReferrals,
    };
  }

  UserPointsModel copyWith({
    int? totalPoints,
    int? availablePoints,
    int? usedPoints,
    String? loyaltyLevel,
    int? totalCheckins,
    int? currentStreak,
    int? longestStreak,
    DateTime? lastCheckinDate,
    int? totalReferrals,
    int? successfulReferrals,
  }) {
    return UserPointsModel(
      id: id,
      userId: userId,
      totalPoints: totalPoints ?? this.totalPoints,
      availablePoints: availablePoints ?? this.availablePoints,
      usedPoints: usedPoints ?? this.usedPoints,
      loyaltyLevel: loyaltyLevel ?? this.loyaltyLevel,
      totalCheckins: totalCheckins ?? this.totalCheckins,
      currentStreak: currentStreak ?? this.currentStreak,
      longestStreak: longestStreak ?? this.longestStreak,
      lastCheckinDate: lastCheckinDate ?? this.lastCheckinDate,
      totalReferrals: totalReferrals ?? this.totalReferrals,
      successfulReferrals: successfulReferrals ?? this.successfulReferrals,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
    );
  }

  @override
  List<Object?> get props => [
        id, userId, totalPoints, availablePoints, 
        currentStreak, loyaltyLevel, lastCheckinDate
      ];
}

class PointsHistoryModel extends Equatable {
  final String id;
  final String userId;
  final int points;
  final int balanceAfter;
  final String transactionType;
  final String? referenceId;
  final String? referenceType;
  final String? description;
  final DateTime createdAt;

  const PointsHistoryModel({
    required this.id,
    required this.userId,
    required this.points,
    required this.balanceAfter,
    required this.transactionType,
    this.referenceId,
    this.referenceType,
    this.description,
    required this.createdAt,
  });

  bool get isGain => points > 0;
  bool get isSpent => points < 0;

  String get transactionTypeLabel {
    switch (transactionType) {
      case 'checkin':
        return 'Check-in quotidien';
      case 'streak_bonus':
        return 'Bonus de série';
      case 'referral_bonus':
        return 'Bonus parrainage';
      case 'purchase_reward':
        return 'Récompense achat';
      case 'review_reward':
        return 'Récompense avis';
      case 'share_reward':
        return 'Bonus partage';
      case 'redeem':
        return 'Utilisation points';
      case 'expired':
        return 'Points expirés';
      case 'admin_adjustment':
        return 'Ajustement admin';
      case 'group_purchase_bonus':
        return 'Bonus achat groupé';
      case 'flash_sale_bonus':
        return 'Bonus vente flash';
      case 'welcome_bonus':
        return 'Bonus bienvenue';
      default:
        return transactionType;
    }
  }

  factory PointsHistoryModel.fromJson(Map<String, dynamic> json) {
    return PointsHistoryModel(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      points: json['points'] as int,
      balanceAfter: json['balance_after'] as int,
      transactionType: json['transaction_type'] as String,
      referenceId: json['reference_id'] as String?,
      referenceType: json['reference_type'] as String?,
      description: json['description'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  @override
  List<Object?> get props => [id, userId, points, transactionType, createdAt];
}

class DailyCheckinModel extends Equatable {
  final String id;
  final String userId;
  final DateTime checkinDate;
  final int pointsEarned;
  final int streakBonus;
  final int totalPoints;
  final int streakDay;
  final DateTime createdAt;

  const DailyCheckinModel({
    required this.id,
    required this.userId,
    required this.checkinDate,
    required this.pointsEarned,
    required this.streakBonus,
    required this.totalPoints,
    required this.streakDay,
    required this.createdAt,
  });

  factory DailyCheckinModel.fromJson(Map<String, dynamic> json) {
    return DailyCheckinModel(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      checkinDate: DateTime.parse(json['checkin_date'] as String),
      pointsEarned: json['points_earned'] as int? ?? 10,
      streakBonus: json['streak_bonus'] as int? ?? 0,
      totalPoints: json['total_points'] as int? ?? 10,
      streakDay: json['streak_day'] as int? ?? 1,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  @override
  List<Object?> get props => [id, userId, checkinDate, streakDay];
}
