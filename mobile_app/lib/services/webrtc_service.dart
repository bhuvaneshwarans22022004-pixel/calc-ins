import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'socket_service.dart';

class WebRTCService extends ChangeNotifier {
  final SocketService socketService;

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;

  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  bool _isMuted = false;
  bool _isVideoOff = false;
  bool _isFrontCamera = true;
  String? _currentTargetUserId;

  bool get isMuted => _isMuted;
  bool get isVideoOff => _isVideoOff;

  WebRTCService({required this.socketService});

  Future<void> initializeRenderers() async {
    await localRenderer.initialize();
    await remoteRenderer.initialize();
  }

  // ICE Servers (Google STUN)
  final Map<String, dynamic> _iceServers = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
    ]
  };

  final Map<String, dynamic> _config = {
    'mandatory': {},
    'optional': [
      {'DtlsSrtpKeyAgreement': true},
    ],
  };

  Future<void> _createPeerConnection() async {
    _peerConnection = await createPeerConnection(_iceServers, _config);

    // Get user audio and video
    final Map<String, dynamic> mediaConstraints = {
      'audio': true,
      'video': {
        'facingMode': 'user',
        'width': {'ideal': 640},
        'height': {'ideal': 480},
      }
    };

    _localStream = await navigator.mediaDevices.getUserMedia(mediaConstraints);
    localRenderer.srcObject = _localStream;

    // Add local tracks to peer connection
    _localStream?.getTracks().forEach((track) {
      _peerConnection?.addTrack(track, _localStream!);
    });

    // Handle remote tracks
    _peerConnection?.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams[0];
        remoteRenderer.srcObject = _remoteStream;
        notifyListeners();
      }
    };

    // Send ICE candidates via socket
    _peerConnection?.onIceCandidate = (RTCIceCandidate candidate) {
      if (_currentTargetUserId != null) {
        socketService.sendIceCandidate(
          to: _currentTargetUserId!,
          candidate: candidate.toMap(),
        );
      }
    };

    // Connection state changes
    _peerConnection?.onConnectionState = (RTCPeerConnectionState state) {
      debugPrint('WebRTC Connection state: $state');
    };
  }

  // Caller initiates call
  Future<void> startCall({
    required String targetUserId,
    required String currentUserId,
    required String currentUserName,
    required String conversationId,
  }) async {
    _currentTargetUserId = targetUserId;
    await _createPeerConnection();

    // Setup socket listeners for this call session
    socketService.onCallAccepted = (data) async {
      final sdp = data['signal'];
      if (sdp != null) {
        await _peerConnection?.setRemoteDescription(
          RTCSessionDescription(sdp['sdp'], sdp['type']),
        );
      }
    };

    socketService.onIceCandidate = (data) async {
      final candidateMap = data['candidate'];
      if (candidateMap != null) {
        await _peerConnection?.addCandidate(
          RTCIceCandidate(
            candidateMap['candidate'],
            candidateMap['sdpMid'],
            candidateMap['sdpMLineIndex'],
          ),
        );
      }
    };

    // Create SDP Offer
    RTCSessionDescription offer = await _peerConnection!.createOffer();
    await _peerConnection!.setLocalDescription(offer);

    socketService.startCall(
      userToCall: targetUserId,
      signalData: {'sdp': offer.sdp, 'type': offer.type},
      from: currentUserId,
      fromName: currentUserName,
      conversationId: conversationId,
    );

    notifyListeners();
  }

  // Callee answers call
  Future<void> answerCall({
    required String callerId,
    required Map<String, dynamic> incomingSignal,
  }) async {
    _currentTargetUserId = callerId;
    await _createPeerConnection();

    socketService.onIceCandidate = (data) async {
      final candidateMap = data['candidate'];
      if (candidateMap != null) {
        await _peerConnection?.addCandidate(
          RTCIceCandidate(
            candidateMap['candidate'],
            candidateMap['sdpMid'],
            candidateMap['sdpMLineIndex'],
          ),
        );
      }
    };

    // Set caller's offer
    await _peerConnection?.setRemoteDescription(
      RTCSessionDescription(incomingSignal['sdp'], incomingSignal['type']),
    );

    // Create SDP Answer
    RTCSessionDescription answer = await _peerConnection!.createAnswer();
    await _peerConnection!.setLocalDescription(answer);

    socketService.answerCall(
      to: callerId,
      signal: {'sdp': answer.sdp, 'type': answer.type},
    );

    notifyListeners();
  }

  void toggleMute() {
    if (_localStream != null) {
      final audioTracks = _localStream!.getAudioTracks();
      if (audioTracks.isNotEmpty) {
        final bool enabled = audioTracks[0].enabled;
        audioTracks[0].enabled = !enabled;
        _isMuted = !audioTracks[0].enabled;
        notifyListeners();
      }
    }
  }

  void toggleVideo() {
    if (_localStream != null) {
      final videoTracks = _localStream!.getVideoTracks();
      if (videoTracks.isNotEmpty) {
        final bool enabled = videoTracks[0].enabled;
        videoTracks[0].enabled = !enabled;
        _isVideoOff = !videoTracks[0].enabled;
        notifyListeners();
      }
    }
  }

  Future<void> switchCamera() async {
    if (_localStream != null) {
      final videoTracks = _localStream!.getVideoTracks();
      if (videoTracks.isNotEmpty) {
        await Helper.switchCamera(videoTracks[0]);
        _isFrontCamera = !_isFrontCamera;
        notifyListeners();
      }
    }
  }

  Future<void> hangUp() async {
    if (_currentTargetUserId != null) {
      socketService.endCall(to: _currentTargetUserId!);
    }
    await disposeConnection();
  }

  Future<void> disposeConnection() async {
    try {
      _localStream?.getTracks().forEach((track) => track.stop());
      await _localStream?.dispose();
      _localStream = null;

      await _remoteStream?.dispose();
      _remoteStream = null;

      await _peerConnection?.close();
      _peerConnection = null;

      localRenderer.srcObject = null;
      remoteRenderer.srcObject = null;
      _currentTargetUserId = null;
      _isMuted = false;
      _isVideoOff = false;
    } catch (e) {
      debugPrint('Error disposing WebRTC connection: $e');
    }
    notifyListeners();
  }

  @override
  void dispose() {
    disposeConnection();
    localRenderer.dispose();
    remoteRenderer.dispose();
    super.dispose();
  }
}

