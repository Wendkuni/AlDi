import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ChatService {
  static final ChatService _instance = ChatService._internal();
  factory ChatService() => _instance;
  ChatService._internal();

  final _supabase = Supabase.instance.client;
  final Map<String, RealtimeChannel> _channels = {};
  final Map<String, List<Function(Map<String, dynamic>)>> _listeners = {};

  /// Subscribe to a conversation
  void subscribeToConversation(
    String conversationId,
    Function(Map<String, dynamic>) onMessage,
  ) {
    if (_channels.containsKey(conversationId)) {
      // Already subscribed, just add listener
      _listeners[conversationId]?.add(onMessage);
      return;
    }

    final channel = _supabase.channel('chat:$conversationId')
      ..onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'messages',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'conversation_id',
          value: conversationId,
        ),
        callback: (payload) {
          final message = payload.newRecord;
          _notifyListeners(conversationId, message);
        },
      )
      ..subscribe();

    _channels[conversationId] = channel;
    _listeners[conversationId] = [onMessage];

    debugPrint('Subscribed to conversation: $conversationId');
  }

  /// Unsubscribe from a conversation
  void unsubscribeFromConversation(String conversationId) {
    final channel = _channels[conversationId];
    if (channel != null) {
      channel.unsubscribe();
      _channels.remove(conversationId);
      _listeners.remove(conversationId);
      debugPrint('Unsubscribed from conversation: $conversationId');
    }
  }

  /// Notify all listeners for a conversation
  void _notifyListeners(String conversationId, Map<String, dynamic> message) {
    final listeners = _listeners[conversationId];
    if (listeners != null) {
      for (var listener in listeners) {
        listener(message);
      }
    }
  }

  /// Get or create conversation between two users
  Future<String?> getOrCreateConversation({
    required String userId1,
    required String userId2,
  }) async {
    try {
      // Check if conversation already exists (in either direction)
      final existingConversation = await _supabase
          .from('conversations')
          .select()
          .or('and(user1_id.eq.$userId1,user2_id.eq.$userId2),and(user1_id.eq.$userId2,user2_id.eq.$userId1)')
          .maybeSingle();

      if (existingConversation != null) {
        return existingConversation['id'] as String;
      }

      // Create new conversation
      final newConversation = await _supabase
          .from('conversations')
          .insert({
            'user1_id': userId1,
            'user2_id': userId2,
            'created_at': DateTime.now().toIso8601String(),
          })
          .select()
          .single();

      return newConversation['id'] as String;
    } catch (e) {
      debugPrint('Error getting/creating conversation: $e');
      return null;
    }
  }

  /// Send a message
  Future<bool> sendMessage({
    required String conversationId,
    required String senderId,
    required String content,
    String? imageUrl,
    String messageType = 'text',
    String? audioUrl,
    int? audioDuration,
  }) async {
    try {
      await _supabase.from('messages').insert({
        'conversation_id': conversationId,
        'sender_id': senderId,
        'content': content,
        'image_url': imageUrl,
        'message_type': messageType,
        'audio_url': audioUrl,
        'audio_duration': audioDuration,
        'created_at': DateTime.now().toIso8601String(),
      });

      // Update conversation's last message
      final lastMessage = messageType == 'voice' ? '🎤 Message vocal' : content;
      await _supabase.from('conversations').update({
        'last_message': lastMessage,
        'last_message_at': DateTime.now().toIso8601String(),
      }).eq('id', conversationId);

      return true;
    } catch (e) {
      debugPrint('Error sending message: $e');
      return false;
    }
  }

  /// Load messages for a conversation
  Future<List<Map<String, dynamic>>> loadMessages(
    String conversationId, {
    int limit = 50,
    DateTime? before,
  }) async {
    try {
      final data = await _supabase
          .from('messages')
          .select('*, sender:users(id, full_name)')
          .eq('conversation_id', conversationId)
          .lt('created_at', before?.toIso8601String() ?? DateTime.now().toIso8601String())
          .order('created_at', ascending: false)
          .limit(limit);
      return List<Map<String, dynamic>>.from(data);
    } catch (e) {
      debugPrint('Error loading messages: $e');
      return [];
    }
  }

  /// Get user conversations
  Future<List<Map<String, dynamic>>> getUserConversations(String userId) async {
    try {
      final data = await _supabase
          .from('conversations')
          .select('''
            *,
            user1:users!conversations_user1_id_fkey(id, full_name),
            user2:users!conversations_user2_id_fkey(id, full_name)
          ''')
          .or('user1_id.eq.$userId,user2_id.eq.$userId')
          .order('last_message_at', ascending: false);

      return List<Map<String, dynamic>>.from(data);
    } catch (e) {
      debugPrint('Error loading conversations: $e');
      return [];
    }
  }

  /// Mark messages as read
  Future<void> markAsRead(String conversationId, String userId) async {
    try {
      await _supabase
          .from('messages')
          .update({'is_read': true})
          .eq('conversation_id', conversationId)
          .neq('sender_id', userId)
          .eq('is_read', false);
    } catch (e) {
      debugPrint('Error marking messages as read: $e');
    }
  }

  /// Dispose all channels
  void dispose() {
    for (var channel in _channels.values) {
      channel.unsubscribe();
    }
    _channels.clear();
    _listeners.clear();
  }
}
