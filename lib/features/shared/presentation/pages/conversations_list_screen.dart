import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_theme.dart';
import 'chat_screen.dart';

/// Liste des conversations pour les vendeurs et acheteurs
class ConversationsListScreen extends StatefulWidget {
  const ConversationsListScreen({super.key});

  @override
  State<ConversationsListScreen> createState() =>
      _ConversationsListScreenState();
}

class _ConversationsListScreenState extends State<ConversationsListScreen> {
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _conversations = [];
  List<Map<String, dynamic>> _filteredConversations = [];
  bool _isLoading = true;
  String _filter = 'all'; // 'all', 'unread', 'read'

  @override
  void initState() {
    super.initState();
    _loadConversations();
  }

  Future<void> _loadConversations() async {
    setState(() => _isLoading = true);

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) {
        setState(() {
          _conversations = [];
          _filteredConversations = [];
          _isLoading = false;
        });
        return;
      }

      // Récupérer toutes les conversations de l'utilisateur
      final data = await _supabase
          .from('conversations')
          .select('*')
          .or('user1_id.eq.$userId,user2_id.eq.$userId')
          .order('last_message_at', ascending: false);

      // Pour chaque conversation, récupérer les infos de l'autre utilisateur
      final List<Map<String, dynamic>> conversationsWithUsers = [];

      for (var conv in data) {
        final otherUserId = conv['user1_id'] == userId
            ? conv['user2_id']
            : conv['user1_id'];

        final otherUser = await _supabase
            .from('users')
            .select('id, full_name, user_type')
            .eq('id', otherUserId)
            .maybeSingle();

        // Compter les messages non lus
        final unreadCount = await _supabase
            .from('messages')
            .select('id')
            .eq('conversation_id', conv['id'])
            .eq('is_read', false)
            .neq('sender_id', userId)
            .count();

        conversationsWithUsers.add({
          ...conv,
          'other_user': otherUser,
          'unread_count': unreadCount.count,
        });
      }

      setState(() {
        _conversations = conversationsWithUsers;
        _applyFilter();
      });
    } catch (e) {
      debugPrint('Erreur chargement conversations: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erreur: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null) return '';
    final date = DateTime.parse(dateStr);
    final now = DateTime.now();
    final diff = now.difference(date);

    if (diff.inDays == 0) {
      return DateFormat('HH:mm').format(date);
    } else if (diff.inDays == 1) {
      return 'Hier';
    } else if (diff.inDays < 7) {
      return DateFormat('EEEE', 'fr').format(date);
    } else {
      return DateFormat('dd/MM/yyyy').format(date);
    }
  }

  void _applyFilter() {
    switch (_filter) {
      case 'unread':
        _filteredConversations = _conversations
            .where((c) => (c['unread_count'] ?? 0) > 0)
            .toList();
        break;
      case 'read':
        _filteredConversations = _conversations
            .where((c) => (c['unread_count'] ?? 0) == 0)
            .toList();
        break;
      default:
        _filteredConversations = List.from(_conversations);
    }
  }

  void _setFilter(String filter) {
    setState(() {
      _filter = filter;
      _applyFilter();
    });
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount = _conversations
        .where((c) => (c['unread_count'] ?? 0) > 0)
        .length;
    final readCount = _conversations
        .where((c) => (c['unread_count'] ?? 0) == 0)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Messages'),
        automaticallyImplyLeading: false,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                _buildFilterChip('all', 'Tous', _conversations.length),
                const SizedBox(width: 8),
                _buildFilterChip('unread', 'Non lus', unreadCount),
                const SizedBox(width: 8),
                _buildFilterChip('read', 'Lus', readCount),
              ],
            ),
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _filteredConversations.isEmpty
          ? _buildEmptyState()
          : RefreshIndicator(
              onRefresh: _loadConversations,
              child: ListView.builder(
                itemCount: _filteredConversations.length,
                itemBuilder: (context, index) {
                  return _buildConversationTile(_filteredConversations[index]);
                },
              ),
            ),
    );
  }

  Widget _buildFilterChip(String filter, String label, int count) {
    final isSelected = _filter == filter;
    return GestureDetector(
      onTap: () => _setFilter(filter),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primaryColor : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppTheme.primaryColor : Colors.grey.shade400,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.grey.shade800,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                fontSize: 13,
              ),
            ),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: isSelected
                    ? Colors.white
                    : AppTheme.primaryColor.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  color: isSelected
                      ? AppTheme.primaryColor
                      : AppTheme.primaryColor,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final userId = _supabase.auth.currentUser?.id;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.chat_bubble_outline,
            size: 80,
            color: Colors.grey.shade300,
          ),
          const SizedBox(height: 16),
          const Text(
            'Aucune conversation',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            userId != null
                ? 'Vos conversations avec les clients\napparaîtront ici'
                : 'Connectez-vous pour voir vos messages',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _buildConversationTile(Map<String, dynamic> conversation) {
    final otherUser = conversation['other_user'] as Map<String, dynamic>?;
    final userName = otherUser?['full_name'] ?? 'Utilisateur';
    final userType = otherUser?['user_type'] ?? 'customer';
    final lastMessage = conversation['last_message'] ?? '';
    final unreadCount = conversation['unread_count'] ?? 0;
    final lastMessageAt = conversation['last_message_at'];

    final isVendor = userType == 'vendor' || userType == 'premium_vendor';

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: isVendor
            ? AppTheme.primaryColor
            : Theme.of(context).primaryColor,
        child: Text(
          userName[0].toUpperCase(),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              userName,
              style: TextStyle(
                fontWeight: unreadCount > 0
                    ? FontWeight.bold
                    : FontWeight.normal,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isVendor)
            Container(
              margin: const EdgeInsets.only(left: 4),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.primaryLight.withOpacity(0.2),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                'Vendeur',
                style: TextStyle(fontSize: 10, color: AppTheme.primaryColor),
              ),
            ),
        ],
      ),
      subtitle: Text(
        lastMessage,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: unreadCount > 0 ? FontWeight.w500 : FontWeight.normal,
          color: unreadCount > 0 ? Colors.black87 : Colors.grey,
        ),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            _formatDate(lastMessageAt),
            style: TextStyle(
              fontSize: 12,
              color: unreadCount > 0
                  ? Theme.of(context).primaryColor
                  : Colors.grey,
            ),
          ),
          if (unreadCount > 0) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Theme.of(context).primaryColor,
                shape: BoxShape.circle,
              ),
              child: Text(
                unreadCount > 99 ? '99+' : '$unreadCount',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ],
      ),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ChatScreen(
              conversationId: conversation['id'],
              otherUserName: userName,
              otherUserId: otherUser?['id'] ?? '',
            ),
          ),
        ).then((_) => _loadConversations()); // Rafraîchir au retour
      },
    );
  }
}
