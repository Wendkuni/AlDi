import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:audio_waveforms/audio_waveforms.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Service pour gérer les messages vocaux (enregistrement et lecture)
class AudioService {
  static final AudioService _instance = AudioService._internal();
  factory AudioService() => _instance;
  AudioService._internal();

  RecorderController? _recorderController;
  final _player = AudioPlayer();
  final _supabase = Supabase.instance.client;
  
  bool _isRecording = false;
  bool _isPlaying = false;
  String? _currentPlayingUrl;
  String? _recordingPath;
  DateTime? _recordingStartTime;
  
  // Callbacks
  Function(Duration)? onRecordingDuration;
  Function(Duration, Duration)? onPlaybackProgress;
  Function()? onPlaybackComplete;

  bool get isRecording => _isRecording;
  bool get isPlaying => _isPlaying;
  String? get currentPlayingUrl => _currentPlayingUrl;
  RecorderController? get recorderController => _recorderController;

  /// Initialiser le service
  Future<void> init() async {
    _player.onPlayerComplete.listen((_) {
      _isPlaying = false;
      _currentPlayingUrl = null;
      onPlaybackComplete?.call();
    });

    _player.onPositionChanged.listen((position) {
      _player.getDuration().then((duration) {
        if (duration != null) {
          onPlaybackProgress?.call(position, duration);
        }
      });
    });
  }

  /// Demander les permissions microphone
  Future<bool> requestPermission() async {
    final status = await Permission.microphone.request();
    return status.isGranted;
  }

  /// Démarrer l'enregistrement
  Future<bool> startRecording() async {
    try {
      if (_isRecording) return false;

      // Vérifier les permissions
      if (!await requestPermission()) {
        debugPrint('Permission microphone refusée');
        return false;
      }

      // Créer le chemin du fichier
      final dir = await getTemporaryDirectory();
      _recordingPath = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

      // Initialiser le recorder controller
      _recorderController = RecorderController()
        ..androidEncoder = AndroidEncoder.aac
        ..androidOutputFormat = AndroidOutputFormat.mpeg4
        ..iosEncoder = IosEncoder.kAudioFormatMPEG4AAC
        ..sampleRate = 44100
        ..bitRate = 128000;

      // Démarrer l'enregistrement
      await _recorderController!.record(path: _recordingPath);

      _isRecording = true;
      _recordingStartTime = DateTime.now();

      // Timer pour la durée
      _startDurationTimer();

      debugPrint('Enregistrement démarré: $_recordingPath');
      return true;
    } catch (e) {
      debugPrint('Erreur démarrage enregistrement: $e');
      return false;
    }
  }

  void _startDurationTimer() {
    Future.doWhile(() async {
      if (!_isRecording) return false;
      await Future.delayed(const Duration(milliseconds: 100));
      if (_recordingStartTime != null && _isRecording) {
        final duration = DateTime.now().difference(_recordingStartTime!);
        onRecordingDuration?.call(duration);
      }
      return _isRecording;
    });
  }

  /// Arrêter l'enregistrement et retourner le chemin du fichier
  Future<String?> stopRecording() async {
    try {
      if (!_isRecording || _recorderController == null) return null;

      final path = await _recorderController!.stop();
      _isRecording = false;
      _recordingStartTime = null;

      debugPrint('Enregistrement arrêté: $path');
      return path ?? _recordingPath;
    } catch (e) {
      debugPrint('Erreur arrêt enregistrement: $e');
      _isRecording = false;
      return null;
    }
  }

  /// Annuler l'enregistrement
  Future<void> cancelRecording() async {
    try {
      if (_isRecording && _recorderController != null) {
        await _recorderController!.stop();
        _isRecording = false;
        _recordingStartTime = null;

        // Supprimer le fichier temporaire
        if (_recordingPath != null) {
          final file = File(_recordingPath!);
          if (await file.exists()) {
            await file.delete();
          }
        }
      }
    } catch (e) {
      debugPrint('Erreur annulation enregistrement: $e');
    }
  }

  /// Uploader un fichier audio vers Supabase Storage
  Future<String?> uploadAudio(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        debugPrint('Fichier audio introuvable: $filePath');
        return null;
      }

      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return null;

      final fileName = 'voice_${const Uuid().v4()}.m4a';
      final storagePath = 'voice_messages/$userId/$fileName';

      final bytes = await file.readAsBytes();
      await _supabase.storage.from('messages').uploadBinary(
        storagePath,
        bytes,
        fileOptions: const FileOptions(
          contentType: 'audio/mp4',
          upsert: true,
        ),
      );

      final url = _supabase.storage.from('messages').getPublicUrl(storagePath);
      
      // Supprimer le fichier temporaire
      await file.delete();

      debugPrint('Audio uploadé: $url');
      return url;
    } catch (e) {
      debugPrint('Erreur upload audio: $e');
      return null;
    }
  }

  /// Jouer un audio depuis une URL
  Future<void> playAudio(String url) async {
    try {
      // Si on joue déjà cet audio, le mettre en pause
      if (_isPlaying && _currentPlayingUrl == url) {
        await pauseAudio();
        return;
      }

      // Si on joue un autre audio, l'arrêter d'abord
      if (_isPlaying) {
        await stopAudio();
      }

      await _player.play(UrlSource(url));
      _isPlaying = true;
      _currentPlayingUrl = url;

      debugPrint('Lecture audio: $url');
    } catch (e) {
      debugPrint('Erreur lecture audio: $e');
    }
  }

  /// Mettre en pause
  Future<void> pauseAudio() async {
    try {
      await _player.pause();
      _isPlaying = false;
    } catch (e) {
      debugPrint('Erreur pause audio: $e');
    }
  }

  /// Reprendre la lecture
  Future<void> resumeAudio() async {
    try {
      await _player.resume();
      _isPlaying = true;
    } catch (e) {
      debugPrint('Erreur reprise audio: $e');
    }
  }

  /// Arrêter la lecture
  Future<void> stopAudio() async {
    try {
      await _player.stop();
      _isPlaying = false;
      _currentPlayingUrl = null;
    } catch (e) {
      debugPrint('Erreur arrêt audio: $e');
    }
  }

  /// Libérer les ressources
  void dispose() {
    _recorderController?.dispose();
    _player.dispose();
  }
}
