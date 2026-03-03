import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yiika_app/core/services/chat_service.dart';
import 'package:yiika_app/core/services/audio_service.dart';
import '../../../../core/services/user_mode_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/error_handler.dart';
import '../widgets/voice_message_widget.dart';

class ChatScreen extends StatefulWidget {
  final String conversationId;
  final String otherUserName;
  final String otherUserId;

  const ChatScreen({
    super.key,
    required this.conversationId,
    required this.otherUserName,
    required this.otherUserId,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _chatService = ChatService();
  final _audioService = AudioService();
  final _supabase = Supabase.instance.client;
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  
  List<Map<String, dynamic>> _messages = [];
  bool _isLoading = true;
  bool _isSending = false;
  
  // États pour l'enregistrement vocal
  bool _isRecording = false;
  Duration _recordingDuration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _initAudio();
    _loadMessages();
    _subscribeToMessages();
    _markMessagesAsRead();
  }

  Future<void> _initAudio() async {
    await _audioService.init();
    _audioService.onRecordingDuration = (duration) {
      if (mounted) {
        setState(() => _recordingDuration = duration);
      }
    };
  }

  @override
  void dispose() {
    _chatService.unsubscribeFromConversation(widget.conversationId);
    _messageController.dispose();
    _scrollController.dispose();
    if (_isRecording) {
      _audioService.cancelRecording();
    }
    super.dispose();
  }

  Future<void> _loadMessages() async {
    setState(() => _isLoading = true);

    try {
      final messages = await _chatService.loadMessages(widget.conversationId);
      setState(() {
        _messages = messages.reversed.toList();
      });
      
      _scrollToBottom();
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

  void _subscribeToMessages() {
    _chatService.subscribeToConversation(
      widget.conversationId,
      (message) {
        if (mounted) {
          setState(() {
            _messages.add(message);
          });
          _scrollToBottom();
          _markMessagesAsRead();
        }
      },
    );
  }

  Future<void> _markMessagesAsRead() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId != null) {
      await _chatService.markAsRead(widget.conversationId, userId);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final content = _messageController.text.trim();
    if (content.isEmpty || _isSending) return;

    setState(() => _isSending = true);

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('Non authentifié');

      final success = await _chatService.sendMessage(
        conversationId: widget.conversationId,
        senderId: userId,
        content: content,
      );

      if (success) {
        _messageController.clear();
      } else {
        throw Exception('Échec de l\'envoi');
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  // Démarrer l'enregistrement vocal
  Future<void> _startRecording() async {
    final started = await _audioService.startRecording();
    if (started) {
      setState(() {
        _isRecording = true;
        _recordingDuration = Duration.zero;
      });
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossible d\'accéder au microphone'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // Arrêter l'enregistrement et envoyer le vocal
  Future<void> _stopAndSendRecording() async {
    if (!_isRecording) return;

    setState(() => _isSending = true);

    try {
      final filePath = await _audioService.stopRecording();
      setState(() => _isRecording = false);

      if (filePath == null) {
        throw Exception('Enregistrement échoué');
      }

      // Uploader l'audio
      final audioUrl = await _audioService.uploadAudio(filePath);
      if (audioUrl == null) {
        throw Exception('Upload échoué');
      }

      // Envoyer le message vocal
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('Non authentifié');

      final durationSeconds = _recordingDuration.inSeconds;
      
      final success = await _chatService.sendMessage(
        conversationId: widget.conversationId,
        senderId: userId,
        content: '🎤 Message vocal',
        messageType: 'voice',
        audioUrl: audioUrl,
        audioDuration: durationSeconds,
      );

      if (!success) {
        throw Exception('Échec de l\'envoi');
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
          _recordingDuration = Duration.zero;
        });
      }
    }
  }

  // Annuler l'enregistrement
  Future<void> _cancelRecording() async {
    await _audioService.cancelRecording();
    setState(() {
      _isRecording = false;
      _recordingDuration = Duration.zero;
    });
  }

  String _formatRecordingDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  Widget _buildMessage(Map<String, dynamic> message) {
    final currentUserId = _supabase.auth.currentUser?.id;
    final isMe = message['sender_id'] == currentUserId;
    final createdAt = DateTime.parse(message['created_at']);
    final sender = message['sender'] as Map<String, dynamic>?;
    final messageType = message['message_type'] ?? 'text';
    final audioUrl = message['audio_url'];
    final audioDuration = message['audio_duration'] ?? 0;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        child: Column(
          crossAxisAlignment:
              isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (!isMe)
              Padding(
                padding: const EdgeInsets.only(left: 8, bottom: 4),
                child: Text(
                  sender?['full_name'] ?? 'Utilisateur',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            
            // Message vocal ou texte
            if (messageType == 'voice' && audioUrl != null)
              Column(
                crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  VoiceMessageWidget(
                    audioUrl: audioUrl,
                    durationSeconds: audioDuration,
                    isMe: isMe,
                  ),
                  const SizedBox(height: 4),
                  Padding(
                    padding: EdgeInsets.only(
                      left: isMe ? 0 : 8,
                      right: isMe ? 8 : 0,
                    ),
                    child: Text(
                      DateFormat('HH:mm').format(createdAt),
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ),
                ],
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: isMe ? AppTheme.primaryColor : Colors.grey.shade200,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(16),
                    topRight: const Radius.circular(16),
                    bottomLeft: Radius.circular(isMe ? 16 : 4),
                    bottomRight: Radius.circular(isMe ? 4 : 16),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message['content'] ?? '',
                      style: TextStyle(
                        color: isMe ? Colors.white : Colors.black87,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      DateFormat('HH:mm').format(createdAt),
                      style: TextStyle(
                        fontSize: 11,
                        color: isMe
                            ? Colors.white.withOpacity(0.7)
                            : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userModeService = UserModeService();
    
    return Scaffold(
      appBar: AppBar(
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
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: const Color(0xFF6A11CB),
              child: Text(
                widget.otherUserName.isNotEmpty
                    ? widget.otherUserName[0].toUpperCase()
                    : '?',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.otherUserName,
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ],
        ),
        elevation: 0,
      ),
      body: Column(
        children: [
          // Messages list
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.chat_bubble_outline,
                              size: 80,
                              color: Colors.grey.shade300,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Aucun message',
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.grey.shade600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Envoyez votre premier message',
                              style: TextStyle(
                                color: Colors.grey.shade500,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(16),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) {
                          final message = _messages[index];
                          return _buildMessage(message);
                        },
                      ),
          ),

          // Message input
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.grey.withOpacity(0.1),
                  blurRadius: 10,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: SafeArea(
              child: _isRecording ? _buildRecordingUI() : _buildInputUI(),
            ),
          ),
        ],
      ),
    );
  }

  // UI pendant l'enregistrement vocal
  Widget _buildRecordingUI() {
    return Row(
      children: [
        // Bouton annuler
        IconButton(
          onPressed: _cancelRecording,
          icon: const Icon(Icons.delete, color: Colors.red),
          tooltip: 'Annuler',
        ),
        
        // Indicateur d'enregistrement
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: Colors.red,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.red.withOpacity(0.5),
                        blurRadius: 8,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Enregistrement... ${_formatRecordingDuration(_recordingDuration)}',
                  style: const TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
        
        const SizedBox(width: 12),
        
        // Bouton envoyer le vocal
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF6A11CB), Color(0xFF2575FC)],
            ),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            icon: _isSending
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : const Icon(Icons.send, color: Colors.white),
            onPressed: _isSending ? null : _stopAndSendRecording,
          ),
        ),
      ],
    );
  }

  // UI de saisie normale
  Widget _buildInputUI() {
    final hasText = _messageController.text.trim().isNotEmpty;
    
    return Row(
      children: [
        // Bouton micro (quand pas de texte)
        if (!hasText)
          GestureDetector(
            onLongPressStart: (_) => _startRecording(),
            onLongPressEnd: (_) {
              if (_isRecording && _recordingDuration.inSeconds >= 1) {
                _stopAndSendRecording();
              } else if (_isRecording) {
                _cancelRecording();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Maintenez plus longtemps pour enregistrer'),
                    duration: Duration(seconds: 2),
                  ),
                );
              }
            },
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.mic,
                color: AppTheme.primaryColor,
                size: 24,
              ),
            ),
          ),
        
        if (!hasText) const SizedBox(width: 8),
        
        // Champ de texte
        Expanded(
          child: TextField(
            controller: _messageController,
            decoration: InputDecoration(
              hintText: 'Écrivez votre message...',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
              filled: true,
              fillColor: Colors.grey.shade100,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 12,
              ),
            ),
            maxLines: null,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _sendMessage(),
          ),
        ),
        
        const SizedBox(width: 12),
        
        // Bouton envoyer
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF6A11CB), Color(0xFF2575FC)],
            ),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            icon: _isSending
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : const Icon(Icons.send, color: Colors.white),
            onPressed: _isSending ? null : _sendMessage,
          ),
        ),
      ],
    );
  }
}
