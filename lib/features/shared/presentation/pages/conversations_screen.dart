import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yiika_app/core/services/chat_service.dart';
import '../../../../core/services/user_mode_service.dart';
import '../../../../core/utils/error_handler.dart';

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key});

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  final _chatService = ChatService();
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _conversations = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadConversations();
  }

  Future<void> _loadConversations() async {
    setState(() => _isLoading = true);

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('Non authentifié');

      final conversations = await _chatService.getUserConversations(userId);
      
      setState(() {
        _conversations = conversations;
      });
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _getOtherUserName(Map<String, dynamic> conversation) {
    final currentUserId = _supabase.auth.currentUser?.id;
    final user1 = conversation['user1'] as Map<String, dynamic>?;
    final user2 = conversation['user2'] as Map<String, dynamic>?;

    if (user1?['id'] == currentUserId) {
      return user2?['full_name'] ?? 'Utilisateur';
    } else {
      return user1?['full_name'] ?? 'Utilisateur';
    }
  }

  String _getOtherUserId(Map<String, dynamic> conversation) {
    final currentUserId = _supabase.auth.currentUser?.id;
    final user1 = conversation['user1'] as Map<String, dynamic>?;
    final user2 = conversation['user2'] as Map<String, dynamic>?;

    if (user1?['id'] == currentUserId) {
      return user2?['id'] ?? '';
    } else {
      return user1?['id'] ?? '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final userModeService = UserModeService();
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Messages'),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(userModeService.isVendorMode ? '/vendor' : '/home');
            }
          },
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _conversations.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.chat_bubble_outline,
                        size: 100,
                        color: Colors.grey.shade300,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Aucune conversation',
                        style: TextStyle(
                          fontSize: 18,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Vos conversations apparaîtront ici',
                        style: TextStyle(
                          color: Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadConversations,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _conversations.length,
                    itemBuilder: (context, index) {
                      final conversation = _conversations[index];
                      final otherUserName = _getOtherUserName(conversation);
                      final lastMessage = conversation['last_message'] as String?;
                      final lastMessageAt = conversation['last_message_at'] != null
                          ? DateTime.parse(conversation['last_message_at'])
                          : null;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(16),
                          leading: CircleAvatar(
                            radius: 28,
                            backgroundColor: const Color(0xFF6A11CB),
                            child: Text(
                              otherUserName.isNotEmpty
                                  ? otherUserName[0].toUpperCase()
                                  : '?',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          title: Text(
                            otherUserName,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 4),
                              Text(
                                lastMessage ?? 'Aucun message',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                ),
                              ),
                              if (lastMessageAt != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  _formatTime(lastMessageAt),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade500,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            context.push('/chat/${conversation['id']}', extra: {
                              'otherUserName': otherUserName,
                              'otherUserId': _getOtherUserId(conversation),
                            });
                          },
                        ),
                      );
                    },
                  ),
                ),
    );
  }

  String _formatTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inMinutes < 1) {
      return 'À l\'instant';
    } else if (difference.inHours < 1) {
      return '${difference.inMinutes} min';
    } else if (difference.inHours < 24) {
      return '${difference.inHours} h';
    } else if (difference.inDays < 7) {
      return '${difference.inDays} j';
    } else {
      return DateFormat('dd/MM').format(dateTime);
    }
  }
}
