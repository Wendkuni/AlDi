import 'package:flutter/material.dart';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:permission_handler/permission_handler.dart';

/// Service pour gérer Agora RTC Engine
/// Utilisé pour les live streams vidéo
class AgoraService {
  static final AgoraService _instance = AgoraService._internal();
  factory AgoraService() => _instance;
  AgoraService._internal();

  // ============================================
  // CONFIGURATION AGORA
  // ============================================
  // Créez un compte gratuit sur https://console.agora.io
  // Puis créez un projet et copiez l'App ID ici
  // 10,000 minutes gratuites par mois !
  // ============================================
  static const String appId = '1d6d8bd1423f4f7c8d7ed393939c0106';

  RtcEngine? _engine;
  bool _isInitialized = false;
  int? _localUid;
  
  // Callbacks pour les événements
  Function(int uid)? onUserJoined;
  Function(int uid)? onUserOffline;
  Function(RtcConnection connection, int elapsed)? onJoinChannelSuccess;
  Function(String error)? onError;
  Function(int count)? onUserCountChanged;
  
  // Liste des utilisateurs distants
  final Set<int> _remoteUsers = {};
  Set<int> get remoteUsers => _remoteUsers;

  /// Vérifier si Agora est configuré
  bool get isConfigured => appId != 'YOUR_AGORA_APP_ID' && appId.isNotEmpty;

  /// Vérifier si initialisé
  bool get isInitialized => _isInitialized;

  /// Obtenir l'engine
  RtcEngine? get engine => _engine;

  /// Initialiser Agora Engine
  Future<bool> initialize() async {
    if (_isInitialized) return true;
    
    if (!isConfigured) {
      debugPrint('⚠️ Agora App ID non configuré!');
      return false;
    }

    try {
      // Demander les permissions
      final permissionsGranted = await requestPermissions();
      if (!permissionsGranted) {
        debugPrint('❌ Permissions non accordées');
        return false;
      }

      // Créer l'engine Agora
      _engine = createAgoraRtcEngine();
      await _engine!.initialize(RtcEngineContext(
        appId: appId,
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
      ));

      // Configuration de base
      await _engine!.enableVideo();
      await _engine!.setVideoEncoderConfiguration(
        const VideoEncoderConfiguration(
          dimensions: VideoDimensions(width: 640, height: 360),
          frameRate: 15,
          bitrate: 800,
          orientationMode: OrientationMode.orientationModeAdaptive,
        ),
      );

      // Configurer les callbacks
      _setupEventHandlers();

      _isInitialized = true;
      debugPrint('✅ Agora Engine initialisé');
      return true;
    } catch (e) {
      debugPrint('❌ Erreur initialisation Agora: $e');
      onError?.call('Erreur initialisation: $e');
      return false;
    }
  }

  /// Demander les permissions caméra et microphone
  Future<bool> requestPermissions() async {
    final cameraStatus = await Permission.camera.request();
    final micStatus = await Permission.microphone.request();

    if (cameraStatus.isGranted && micStatus.isGranted) {
      debugPrint('✅ Permissions caméra et micro accordées');
      return true;
    }

    debugPrint('❌ Permissions refusées - Camera: $cameraStatus, Mic: $micStatus');
    return false;
  }

  /// Configurer les gestionnaires d'événements
  void _setupEventHandlers() {
    _engine?.registerEventHandler(
      RtcEngineEventHandler(
        onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
          debugPrint('✅ Rejoint le canal: ${connection.channelId}, uid: ${connection.localUid}');
          _localUid = connection.localUid;
          onJoinChannelSuccess?.call(connection, elapsed);
        },
        onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
          debugPrint('👤 Utilisateur rejoint: $remoteUid');
          _remoteUsers.add(remoteUid);
          onUserJoined?.call(remoteUid);
          onUserCountChanged?.call(_remoteUsers.length);
        },
        onUserOffline: (RtcConnection connection, int remoteUid, UserOfflineReasonType reason) {
          debugPrint('👤 Utilisateur parti: $remoteUid');
          _remoteUsers.remove(remoteUid);
          onUserOffline?.call(remoteUid);
          onUserCountChanged?.call(_remoteUsers.length);
        },
        onError: (ErrorCodeType err, String msg) {
          debugPrint('❌ Erreur Agora: $err - $msg');
          onError?.call('$err: $msg');
        },
        onConnectionStateChanged: (RtcConnection connection, ConnectionStateType state, ConnectionChangedReasonType reason) {
          debugPrint('🔗 État connexion: $state, raison: $reason');
        },
      ),
    );
  }

  /// Rejoindre un canal en tant que DIFFUSEUR (broadcaster)
  /// Pour les vendeurs qui font un live
  Future<bool> joinChannelAsBroadcaster({
    required String channelName,
    String? token,
    int uid = 0,
  }) async {
    if (!_isInitialized) {
      final success = await initialize();
      if (!success) return false;
    }

    try {
      // Configuration pour broadcaster
      await _engine!.setClientRole(role: ClientRoleType.clientRoleBroadcaster);
      await _engine!.enableLocalVideo(true);
      await _engine!.enableLocalAudio(true);

      // Prévisualisation locale
      await _engine!.startPreview();

      // Rejoindre le canal
      await _engine!.joinChannel(
        token: token ?? '',
        channelId: channelName,
        uid: uid,
        options: const ChannelMediaOptions(
          autoSubscribeAudio: true,
          autoSubscribeVideo: true,
          publishCameraTrack: true,
          publishMicrophoneTrack: true,
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
        ),
      );

      debugPrint('✅ Rejoint canal comme broadcaster: $channelName');
      return true;
    } catch (e) {
      debugPrint('❌ Erreur join broadcaster: $e');
      onError?.call('Erreur connexion: $e');
      return false;
    }
  }

  /// Rejoindre un canal en tant que SPECTATEUR (audience)
  /// Pour les clients qui regardent un live
  Future<bool> joinChannelAsAudience({
    required String channelName,
    String? token,
    int uid = 0,
  }) async {
    if (!_isInitialized) {
      final success = await initialize();
      if (!success) return false;
    }

    try {
      // Configuration pour audience
      await _engine!.setClientRole(role: ClientRoleType.clientRoleAudience);
      await _engine!.enableLocalVideo(false);
      await _engine!.enableLocalAudio(false);

      // Rejoindre le canal
      await _engine!.joinChannel(
        token: token ?? '',
        channelId: channelName,
        uid: uid,
        options: const ChannelMediaOptions(
          autoSubscribeAudio: true,
          autoSubscribeVideo: true,
          publishCameraTrack: false,
          publishMicrophoneTrack: false,
          clientRoleType: ClientRoleType.clientRoleAudience,
        ),
      );

      debugPrint('✅ Rejoint canal comme audience: $channelName');
      return true;
    } catch (e) {
      debugPrint('❌ Erreur join audience: $e');
      onError?.call('Erreur connexion: $e');
      return false;
    }
  }

  /// Quitter le canal
  Future<void> leaveChannel() async {
    try {
      await _engine?.leaveChannel();
      _remoteUsers.clear();
      debugPrint('✅ Canal quitté');
    } catch (e) {
      debugPrint('❌ Erreur leave channel: $e');
    }
  }

  /// Activer/désactiver le micro
  Future<void> toggleMicrophone(bool enabled) async {
    try {
      await _engine?.muteLocalAudioStream(!enabled);
      debugPrint(enabled ? '🎤 Micro activé' : '🔇 Micro désactivé');
    } catch (e) {
      debugPrint('❌ Erreur toggle micro: $e');
    }
  }

  /// Activer/désactiver la caméra
  Future<void> toggleCamera(bool enabled) async {
    try {
      await _engine?.muteLocalVideoStream(!enabled);
      debugPrint(enabled ? '📹 Caméra activée' : '📷 Caméra désactivée');
    } catch (e) {
      debugPrint('❌ Erreur toggle caméra: $e');
    }
  }

  /// Changer de caméra (front/back)
  Future<void> switchCamera() async {
    try {
      await _engine?.switchCamera();
      debugPrint('🔄 Caméra changée');
    } catch (e) {
      debugPrint('❌ Erreur switch caméra: $e');
    }
  }

  /// Widget pour afficher la vidéo locale (broadcaster)
  Widget buildLocalVideoView() {
    if (_engine == null) {
      return _buildPlaceholder('Caméra non disponible');
    }
    
    return AgoraVideoView(
      controller: VideoViewController(
        rtcEngine: _engine!,
        canvas: const VideoCanvas(uid: 0),
      ),
    );
  }

  /// Widget pour afficher la vidéo distante (audience)
  Widget buildRemoteVideoView(int remoteUid) {
    if (_engine == null) {
      return _buildPlaceholder('Vidéo non disponible');
    }

    return AgoraVideoView(
      controller: VideoViewController.remote(
        rtcEngine: _engine!,
        canvas: VideoCanvas(uid: remoteUid),
        connection: RtcConnection(channelId: ''),
      ),
    );
  }

  /// Widget placeholder
  Widget _buildPlaceholder(String message) {
    return Container(
      color: Colors.grey[900],
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.videocam_off, size: 48, color: Colors.grey[600]),
            const SizedBox(height: 8),
            Text(
              message,
              style: TextStyle(color: Colors.grey[500]),
            ),
          ],
        ),
      ),
    );
  }

  /// Libérer les ressources
  Future<void> dispose() async {
    try {
      await _engine?.leaveChannel();
      await _engine?.release();
      _engine = null;
      _isInitialized = false;
      _remoteUsers.clear();
      debugPrint('✅ Agora Engine libéré');
    } catch (e) {
      debugPrint('❌ Erreur dispose Agora: $e');
    }
  }
}
