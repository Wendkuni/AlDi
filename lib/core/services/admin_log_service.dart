import 'package:logger/logger.dart';
import 'supabase_service.dart';

class AdminLogService {
  static final Logger _logger = Logger();
  static final _supabase = SupabaseService.client;

  // Actions disponibles
  static const String actionLogin = 'login';
  static const String actionLogout = 'logout';
  static const String actionCreateAdmin = 'create_admin';
  static const String actionUpdateAdmin = 'update_admin';
  static const String actionDeleteAdmin = 'delete_admin';
  static const String actionCreateUser = 'create_user';
  static const String actionUpdateUser = 'update_user';
  static const String actionDeleteUser = 'delete_user';
  static const String actionBanUser = 'ban_user';
  static const String actionCreateProduct = 'create_product';
  static const String actionUpdateProduct = 'update_product';
  static const String actionDeleteProduct = 'delete_product';
  static const String actionUpdateOrder = 'update_order';
  static const String actionCancelOrder = 'cancel_order';
  static const String actionRefundPayment = 'refund_payment';
  static const String actionViewReport = 'view_report';
  static const String actionExportData = 'export_data';

  // Catégories
  static const String categoryAuth = 'auth';
  static const String categoryAdmins = 'admins';
  static const String categoryUsers = 'users';
  static const String categoryProducts = 'products';
  static const String categoryOrders = 'orders';
  static const String categoryPayments = 'payments';
  static const String categoryReports = 'reports';
  static const String categorySettings = 'settings';

  /// Enregistrer une action admin
  static Future<void> logAction({
    required String adminId,
    required String action,
    required String category,
    String? targetType,
    String? targetId,
    Map<String, dynamic>? changes,
    String? description,
    String? ipAddress,
    String? userAgent,
  }) async {
    try {
      await _supabase.from('admin_logs').insert({
        'admin_id': adminId,
        'action': action,
        'category': category,
        'target_type': targetType,
        'target_id': targetId,
        'changes': changes,
        'description': description,
        'ip_address': ipAddress,
        'user_agent': userAgent,
      });
      _logger.i('Admin action logged: $action by $adminId');
    } catch (e) {
      _logger.e('Error logging admin action: $e');
    }
  }

  /// Créer une session admin
  static Future<String?> createSession({
    required String adminId,
    required String adminEmail,
    required String adminName,
    String? ipAddress,
    String? userAgent,
  }) async {
    try {
      final response = await _supabase.from('admin_sessions').insert({
        'admin_id': adminId,
        'admin_email': adminEmail,
        'admin_name': adminName,
        'ip_address': ipAddress,
        'user_agent': userAgent,
        'is_active': true,
      }).select().single();

      // Log l'action de connexion
      await logAction(
        adminId: adminId,
        action: actionLogin,
        category: categoryAuth,
        description: 'Admin logged in',
        ipAddress: ipAddress,
        userAgent: userAgent,
      );

      return response['id'] as String;
    } catch (e) {
      _logger.e('Error creating admin session: $e');
      return null;
    }
  }

  /// Terminer une session admin
  static Future<void> endSession(String sessionId, String adminId) async {
    try {
      await _supabase.from('admin_sessions').update({
        'logout_at': DateTime.now().toIso8601String(),
        'is_active': false,
      }).eq('id', sessionId);

      // Log l'action de déconnexion
      await logAction(
        adminId: adminId,
        action: actionLogout,
        category: categoryAuth,
        description: 'Admin logged out',
      );
    } catch (e) {
      _logger.e('Error ending admin session: $e');
    }
  }

  /// Obtenir les sessions actives
  static Future<List<Map<String, dynamic>>> getActiveSessions() async {
    try {
      final response = await _supabase
          .from('admin_sessions')
          .select()
          .eq('is_active', true)
          .order('login_at', ascending: false);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      _logger.e('Error getting active sessions: $e');
      return [];
    }
  }

  /// Obtenir les logs d'un admin
  static Future<List<Map<String, dynamic>>> getAdminLogs({
    String? adminId,
    String? category,
    DateTime? startDate,
    DateTime? endDate,
    int limit = 100,
  }) async {
    try {
      var query = _supabase.from('admin_logs').select();

      if (adminId != null) {
        query = query.eq('admin_id', adminId);
      }

      if (category != null) {
        query = query.eq('category', category);
      }

      if (startDate != null) {
        query = query.gte('created_at', startDate.toIso8601String());
      }

      if (endDate != null) {
        query = query.lte('created_at', endDate.toIso8601String());
      }

      final response = await query
          .order('created_at', ascending: false)
          .limit(limit);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      _logger.e('Error getting admin logs: $e');
      return [];
    }
  }

  /// Obtenir les statistiques d'activité
  static Future<Map<String, dynamic>> getActivityStats({
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      // Obtenir le nombre total d'actions
      var query = _supabase.from('admin_logs').select();

      if (startDate != null) {
        query = query.gte('created_at', startDate.toIso8601String());
      }

      if (endDate != null) {
        query = query.lte('created_at', endDate.toIso8601String());
      }

      final response = await query;
      final totalActions = response.length;

      // Obtenir les admins actifs
      final activeSessions = await getActiveSessions();

      // Obtenir les actions par catégorie
      final categoryStats = await _supabase
          .from('admin_logs')
          .select('category')
          .gte('created_at', (startDate ?? DateTime.now().subtract(const Duration(days: 30))).toIso8601String());

      final categoryCount = <String, int>{};
      for (var log in categoryStats) {
        final category = log['category'] as String;
        categoryCount[category] = (categoryCount[category] ?? 0) + 1;
      }

      return {
        'total_actions': totalActions,
        'active_admins': activeSessions.length,
        'category_stats': categoryCount,
        'active_sessions': activeSessions,
      };
    } catch (e) {
      _logger.e('Error getting activity stats: $e');
      return {};
    }
  }

  /// Log d'une action de création
  static Future<void> logCreate({
    required String adminId,
    required String targetType,
    required String targetId,
    required String category,
    Map<String, dynamic>? data,
    String? ipAddress,
    String? userAgent,
  }) async {
    await logAction(
      adminId: adminId,
      action: 'create_$targetType',
      category: category,
      targetType: targetType,
      targetId: targetId,
      changes: {'created': data},
      description: 'Created new $targetType',
      ipAddress: ipAddress,
      userAgent: userAgent,
    );
  }

  /// Log d'une action de mise à jour
  static Future<void> logUpdate({
    required String adminId,
    required String targetType,
    required String targetId,
    required String category,
    Map<String, dynamic>? oldData,
    Map<String, dynamic>? newData,
    String? ipAddress,
    String? userAgent,
  }) async {
    await logAction(
      adminId: adminId,
      action: 'update_$targetType',
      category: category,
      targetType: targetType,
      targetId: targetId,
      changes: {'old': oldData, 'new': newData},
      description: 'Updated $targetType',
      ipAddress: ipAddress,
      userAgent: userAgent,
    );
  }

  /// Log d'une action de suppression
  static Future<void> logDelete({
    required String adminId,
    required String targetType,
    required String targetId,
    required String category,
    Map<String, dynamic>? data,
    String? ipAddress,
    String? userAgent,
  }) async {
    await logAction(
      adminId: adminId,
      action: 'delete_$targetType',
      category: category,
      targetType: targetType,
      targetId: targetId,
      changes: {'deleted': data},
      description: 'Deleted $targetType',
      ipAddress: ipAddress,
      userAgent: userAgent,
    );
  }
}
