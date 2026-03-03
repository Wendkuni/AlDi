import 'package:flutter/material.dart';
import '../../../../core/services/audio_service.dart';
import '../../../../core/theme/app_theme.dart';

/// Widget pour afficher et jouer un message vocal
class VoiceMessageWidget extends StatefulWidget {
  final String audioUrl;
  final int durationSeconds;
  final bool isMe;

  const VoiceMessageWidget({
    super.key,
    required this.audioUrl,
    required this.durationSeconds,
    required this.isMe,
  });

  @override
  State<VoiceMessageWidget> createState() => _VoiceMessageWidgetState();
}

class _VoiceMessageWidgetState extends State<VoiceMessageWidget> {
  final _audioService = AudioService();
  bool _isPlaying = false;
  double _progress = 0.0;
  Duration _currentPosition = Duration.zero;

  @override
  void initState() {
    super.initState();
    _setupAudioCallbacks();
  }

  void _setupAudioCallbacks() {
    _audioService.onPlaybackProgress = (position, duration) {
      if (mounted && _audioService.currentPlayingUrl == widget.audioUrl) {
        setState(() {
          _currentPosition = position;
          _progress = position.inMilliseconds / duration.inMilliseconds;
        });
      }
    };

    _audioService.onPlaybackComplete = () {
      if (mounted && _audioService.currentPlayingUrl == null) {
        setState(() {
          _isPlaying = false;
          _progress = 0.0;
          _currentPosition = Duration.zero;
        });
      }
    };
  }

  String _formatDuration(int seconds) {
    final minutes = seconds ~/ 60;
    final secs = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  String _formatPosition(Duration position) {
    final minutes = position.inMinutes;
    final seconds = position.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  void _togglePlay() async {
    if (_isPlaying) {
      await _audioService.pauseAudio();
      setState(() => _isPlaying = false);
    } else {
      await _audioService.playAudio(widget.audioUrl);
      setState(() => _isPlaying = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final backgroundColor = widget.isMe 
        ? AppTheme.primaryColor 
        : Colors.grey.shade200;
    final foregroundColor = widget.isMe 
        ? Colors.white 
        : Colors.black87;
    final progressColor = widget.isMe 
        ? Colors.white.withOpacity(0.5) 
        : AppTheme.primaryColor.withOpacity(0.3);
    final progressActiveColor = widget.isMe 
        ? Colors.white 
        : AppTheme.primaryColor;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Bouton play/pause
          GestureDetector(
            onTap: _togglePlay,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: foregroundColor.withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _isPlaying ? Icons.pause : Icons.play_arrow,
                color: foregroundColor,
                size: 24,
              ),
            ),
          ),
          const SizedBox(width: 8),
          
          // Barre de progression et durée
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Barre de progression
                SizedBox(
                  width: 120,
                  child: LinearProgressIndicator(
                    value: _progress,
                    backgroundColor: progressColor,
                    valueColor: AlwaysStoppedAnimation<Color>(progressActiveColor),
                    minHeight: 4,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 4),
                
                // Durée
                Text(
                  _isPlaying 
                      ? _formatPosition(_currentPosition)
                      : _formatDuration(widget.durationSeconds),
                  style: TextStyle(
                    color: foregroundColor.withOpacity(0.7),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          
          const SizedBox(width: 8),
          
          // Icône micro
          Icon(
            Icons.mic,
            color: foregroundColor.withOpacity(0.5),
            size: 16,
          ),
        ],
      ),
    );
  }
}
