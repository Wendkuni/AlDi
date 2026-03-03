import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Service pour gérer les live streams
/// Utilise Agora pour le streaming vidéo
class LiveStreamService {
  static final LiveStreamService _instance = LiveStreamService._internal();
  factory LiveStreamService() => _instance;
  LiveStreamService._internal();

  final _supabase = Supabase.instance.client;

  // Configuration Agora (à remplacer par vos vraies clés)
  static const String agoraAppId = 'YOUR_AGORA_APP_ID';
  
  /// Créer un nouveau live stream
  Future<Map<String, dynamic>?> createLiveStream({
    required String vendorId,
    required String title,
    required String description,
    String? thumbnailUrl,
  }) async {
    try {
      final response = await _supabase.from('live_streams').insert({
        'vendor_id': vendorId,
        'title': title,
        'description': description,
        'thumbnail_url': thumbnailUrl,
        'is_live': false,
        'viewer_count': 0,
        'created_at': DateTime.now().toIso8601String(),
      }).select().single();

      debugPrint('Live stream created: ${response['id']}');
      return response;
    } catch (e) {
      debugPrint('Error creating live stream: $e');
      return null;
    }
  }

  /// Démarrer un live stream
  Future<bool> startLiveStream(String streamId) async {
    try {
      await _supabase.from('live_streams').update({
        'is_live': true,
        'started_at': DateTime.now().toIso8601String(),
        'viewer_count': 0,
      }).eq('id', streamId);

      debugPrint('Live stream started: $streamId');
      return true;
    } catch (e) {
      debugPrint('Error starting live stream: $e');
      return false;
    }
  }

  /// Arrêter un live stream
  Future<bool> endLiveStream(String streamId) async {
    try {
      await _supabase.from('live_streams').update({
        'is_live': false,
        'ended_at': DateTime.now().toIso8601String(),
      }).eq('id', streamId);

      debugPrint('Live stream ended: $streamId');
      return true;
    } catch (e) {
      debugPrint('Error ending live stream: $e');
      return false;
    }
  }

  /// Mettre à jour le nombre de viewers
  Future<void> updateViewerCount(String streamId, int count) async {
    try {
      await _supabase.from('live_streams').update({
        'viewer_count': count,
      }).eq('id', streamId);
    } catch (e) {
      debugPrint('Error updating viewer count: $e');
    }
  }

  /// Obtenir tous les lives en cours
  Future<List<Map<String, dynamic>>> getActiveLiveStreams() async {
    try {
      final response = await _supabase
          .from('live_streams')
          .select('*')
          .eq('is_live', true)
          .order('started_at', ascending: false);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('Error getting active live streams: $e');
      return [];
    }
  }

  /// Obtenir les lives d'un vendeur
  Future<List<Map<String, dynamic>>> getVendorLiveStreams(String vendorId) async {
    try {
      final response = await _supabase
          .from('live_streams')
          .select()
          .eq('vendor_id', vendorId)
          .order('created_at', ascending: false)
          .limit(20);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('Error getting vendor live streams: $e');
      return [];
    }
  }

  /// Obtenir les détails d'un live stream
  Future<Map<String, dynamic>?> getLiveStreamDetails(String streamId) async {
    try {
      final response = await _supabase
          .from('live_streams')
          .select('*')
          .eq('id', streamId)
          .single();

      return response;
    } catch (e) {
      debugPrint('Error getting live stream details: $e');
      return null;
    }
  }

  /// Supprimer un live stream
  Future<bool> deleteLiveStream(String streamId) async {
    try {
      await _supabase.from('live_streams').delete().eq('id', streamId);
      debugPrint('Live stream deleted: $streamId');
      return true;
    } catch (e) {
      debugPrint('Error deleting live stream: $e');
      return false;
    }
  }

  /// Générer un token Agora
  /// Note: En production, cela doit être fait côté serveur pour la sécurité
  String generateAgoraToken(String channelName, int uid) {
    // TODO: Implémenter la génération de token côté serveur
    // Pour le développement, vous pouvez utiliser un token temporaire depuis Agora Console
    return '';
  }

  /// S'abonner aux changements de viewer count (Realtime)
  RealtimeChannel subscribeToLiveStream(
    String streamId,
    Function(Map<String, dynamic>) onUpdate,
  ) {
    final channel = _supabase.channel('live:$streamId')
      ..onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'live_streams',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'id',
          value: streamId,
        ),
        callback: (payload) {
          onUpdate(payload.newRecord);
        },
      )
      ..subscribe();

    return channel;
  }

  // ============================================
  // NOUVELLES MÉTHODES POUR L'HISTORIQUE DES LIVES
  // ============================================

  /// Obtenir tous les lives avec leur statut pour un utilisateur
  /// Retourne: lives en cours, manqués (7 jours), et regardés (30 jours)
  Future<Map<String, List<Map<String, dynamic>>>> getLivesWithStatus() async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      final now = DateTime.now();
      
      // Dates limites différentes selon le type
      final missedCutoff = now.subtract(const Duration(days: 7));   // 7 jours pour manqués
      final watchedCutoff = now.subtract(const Duration(days: 30)); // 30 jours pour regardés
      
      // Récupérer les lives des 30 derniers jours (on filtre après)
      final allLives = await _supabase
          .from('live_streams')
          .select('*')
          .gte('created_at', watchedCutoff.toIso8601String())
          .order('created_at', ascending: false);

      debugPrint('📺 Lives trouvés (30j): ${allLives.length}');

      // Si utilisateur connecté, récupérer ses vues
      Set<String> watchedLiveIds = {};
      if (userId != null) {
        try {
          final viewerRecords = await _supabase
              .from('live_viewers')
              .select('live_id, watch_duration_seconds, watched_replay')
              .eq('user_id', userId);
          
          for (var record in viewerRecords) {
            if ((record['watch_duration_seconds'] ?? 0) > 30 || 
                record['watched_replay'] == true) {
              watchedLiveIds.add(record['live_id']);
            }
          }
        } catch (e) {
          debugPrint('Note: Table live_viewers peut ne pas exister: $e');
        }
      }

      // Catégoriser les lives
      final List<Map<String, dynamic>> liveLives = [];
      final List<Map<String, dynamic>> missedLives = [];
      final List<Map<String, dynamic>> watchedLives = [];

      for (var live in allLives) {
        final liveMap = Map<String, dynamic>.from(live);
        final createdAt = DateTime.tryParse(live['created_at'] ?? '');
        
        // Charger les infos du vendeur si possible
        try {
          final vendorId = live['vendor_id'];
          if (vendorId != null) {
            final vendorData = await _supabase
                .from('vendors')
                .select('business_name, logo_url')
                .eq('user_id', vendorId)
                .maybeSingle();
            
            if (vendorData != null) {
              liveMap['vendor_name'] = vendorData['business_name'];
              liveMap['vendor_logo'] = vendorData['logo_url'];
            }
          }
        } catch (e) {
          // Ignorer les erreurs de chargement vendeur
        }
        
        // Calculer la durée si pas déjà définie
        if (liveMap['duration_seconds'] == null && live['started_at'] != null && live['ended_at'] != null) {
          try {
            final start = DateTime.parse(live['started_at']);
            final end = DateTime.parse(live['ended_at']);
            liveMap['duration_seconds'] = end.difference(start).inSeconds;
          } catch (_) {}
        }
        
        if (live['is_live'] == true) {
          // En direct → toujours affiché
          liveMap['status'] = 'live';
          liveLives.add(liveMap);
        } else if (watchedLiveIds.contains(live['id'])) {
          // Regardé → 30 jours
          liveMap['status'] = 'watched';
          watchedLives.add(liveMap);
        } else if (createdAt != null && createdAt.isAfter(missedCutoff)) {
          // Manqué → seulement 7 derniers jours
          liveMap['status'] = 'missed';
          missedLives.add(liveMap);
        }
        // Les lives > 7 jours non regardés sont ignorés
      }
      
      debugPrint('📺 En direct: ${liveLives.length}, Manqués (7j): ${missedLives.length}, Regardés (30j): ${watchedLives.length}');

      return {
        'live': liveLives,
        'missed': missedLives,
        'watched': watchedLives,
      };
    } catch (e) {
      debugPrint('Error getting lives with status: $e');
      return {'live': [], 'missed': [], 'watched': []};
    }
  }

  /// Enregistrer quand un utilisateur rejoint un live
  Future<void> joinLive(String liveId) async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return;

      await _supabase.from('live_viewers').upsert({
        'live_id': liveId,
        'user_id': userId,
        'joined_at': DateTime.now().toIso8601String(),
      }, onConflict: 'live_id,user_id');

      // Incrémenter le compteur
      await _supabase.rpc('increment_viewer_count', params: {'stream_id': liveId});
    } catch (e) {
      debugPrint('Error joining live: $e');
    }
  }

  /// Enregistrer quand un utilisateur quitte un live
  Future<void> leaveLive(String liveId, int watchDurationSeconds) async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return;

      await _supabase
          .from('live_viewers')
          .update({
            'left_at': DateTime.now().toIso8601String(),
            'watch_duration_seconds': watchDurationSeconds,
          })
          .eq('live_id', liveId)
          .eq('user_id', userId);

      // Décrémenter le compteur
      await _supabase.rpc('decrement_viewer_count', params: {'stream_id': liveId});
    } catch (e) {
      debugPrint('Error leaving live: $e');
    }
  }

  /// Marquer un replay comme regardé
  Future<void> markReplayWatched(String liveId) async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return;

      await _supabase.from('live_viewers').upsert({
        'live_id': liveId,
        'user_id': userId,
        'watched_replay': true,
      }, onConflict: 'live_id,user_id');
    } catch (e) {
      debugPrint('Error marking replay watched: $e');
    }
  }

  /// Activer/Désactiver le replay pour un live terminé
  Future<bool> setReplayEnabled(String liveId, bool enabled, {String? replayUrl}) async {
    try {
      await _supabase.from('live_streams').update({
        'replay_enabled': enabled,
        if (replayUrl != null) 'replay_url': replayUrl,
      }).eq('id', liveId);
      return true;
    } catch (e) {
      debugPrint('Error setting replay: $e');
      return false;
    }
  }

  /// Formater la durée en texte lisible
  static String formatDuration(int? seconds) {
    if (seconds == null || seconds == 0) return 'N/A';
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    if (hours > 0) {
      return '${hours}h ${minutes}min';
    }
    return '${minutes}min';
  }

  /// Formater la date relative
  static String formatRelativeTime(String? dateStr) {
    if (dateStr == null) return '';
    try {
      final date = DateTime.parse(dateStr);
      final now = DateTime.now();
      final diff = now.difference(date);
      
      if (diff.inMinutes < 1) return 'À l\'instant';
      if (diff.inHours < 1) return 'Il y a ${diff.inMinutes}min';
      if (diff.inDays < 1) return 'Il y a ${diff.inHours}h';
      if (diff.inDays == 1) return 'Hier';
      if (diff.inDays < 7) return 'Il y a ${diff.inDays} jours';
      return '${date.day}/${date.month}/${date.year}';
    } catch (e) {
      return '';
    }
  }
}
