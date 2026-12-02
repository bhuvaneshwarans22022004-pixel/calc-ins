import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:provider/provider.dart';
import '../services/socket_service.dart';

class CameraSharingScreen extends StatefulWidget {
  final String adminId;
  final String adminName;

  const CameraSharingScreen({
    super.key,
    required this.adminId,
    required this.adminName,
  });

  @override
  State<CameraSharingScreen> createState() => _CameraSharingScreenState();
}

class _CameraSharingScreenState extends State<CameraSharingScreen> {
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  late SocketService _socketService;

  String _currentFacing = 'front';
  bool _isInitialized = false;
  bool _isClosed = false;
  String? _errorText;
  final List<RTCIceCandidate> _pendingCandidates = [];
  bool _remoteDescriptionSet = false;

  final Map<String, dynamic> _iceServers = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
    ],
  };

  @override
  void initState() {
    super.initState();
    _socketService = context.read<SocketService>();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startSharing());
  }

  Future<void> _startSharing() async {
    try {
      await _localRenderer.initialize();

      _peerConnection = await createPeerConnection(_iceServers, {
        'mandatory': {},
        'optional': [
          {'DtlsSrtpKeyAgreement': true},
        ],
      });

      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': false,
        'video': {
          'facingMode': 'user',
          'width': {'ideal': 640},
          'height': {'ideal': 480},
        },
      });

      _localRenderer.srcObject = _localStream;
      for (final track in _localStream!.getTracks()) {
        await _peerConnection!.addTrack(track, _localStream!);
      }

      _peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
        _socketService.sendCameraIceCandidate(
          to: widget.adminId,
          candidate: candidate.toMap(),
        );
      };

      _socketService.onCameraAnswer = (data) async {
        final signal = data['signal'];
        if (signal != null && _peerConnection != null) {
          await _peerConnection!.setRemoteDescription(
            RTCSessionDescription(signal['sdp'], signal['type']),
          );
          _remoteDescriptionSet = true;
          for (final c in _pendingCandidates) {
            await _peerConnection!.addCandidate(c);
          }
          _pendingCandidates.clear();
        }
      };

      _socketService.onCameraIceCandidate = (data) async {
        final candidateMap = data['candidate'];
        if (candidateMap != null && _peerConnection != null) {
          final candidate = RTCIceCandidate(
            candidateMap['candidate'],
            candidateMap['sdpMid'],
            candidateMap['sdpMLineIndex'],
          );
          if (_remoteDescriptionSet) {
            await _peerConnection!.addCandidate(candidate);
          } else {
            _pendingCandidates.add(candidate);
          }
        }
      };

      _socketService.onCameraSwitchCommand = (data) async {
        final desiredFacing = (data['facing'] as String?) ?? 'front';
        await _switchToFacing(desiredFacing);
      };

      _socketService.onCameraStopped = (_) {
        if (mounted && !_isClosed) {
          _isClosed = true;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Admin stopped viewing your camera')),
          );
          Navigator.of(context).pop();
        }
      };

      final offer = await _peerConnection!.createOffer();
      await _peerConnection!.setLocalDescription(offer);

      _socketService.sendCameraOffer(
        to: widget.adminId,
        signal: {'sdp': offer.sdp, 'type': offer.type},
      );

      if (mounted) {
        setState(() => _isInitialized = true);
      }
    } catch (e) {
      debugPrint('Error starting camera sharing: $e');
      _socketService.stopCameraSession(targetId: widget.adminId);
      if (mounted) {
        setState(() => _errorText = 'Could not access device camera: $e');
      }
    }
  }

  Future<void> _switchToFacing(String desiredFacing) async {
    if (_localStream == null) return;
    final videoTracks = _localStream!.getVideoTracks();
    if (videoTracks.isEmpty) return;

    if (_currentFacing != desiredFacing) {
      await Helper.switchCamera(videoTracks.first);
      if (mounted) {
        setState(() => _currentFacing = desiredFacing);
      } else {
        _currentFacing = desiredFacing;
      }
    }
    _socketService.emitCameraSwitched(to: widget.adminId, facing: _currentFacing);
  }

  Future<void> _stopSharing({bool popScreen = true}) async {
    if (_isClosed) return;
    _isClosed = true;
    _socketService.stopCameraSession(targetId: widget.adminId);
    await _cleanupWebRTC();
    if (popScreen && mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _cleanupWebRTC() async {
    _socketService.onCameraAnswer = null;
    _socketService.onCameraIceCandidate = null;
    _socketService.onCameraSwitchCommand = null;
    _socketService.onCameraStopped = null;

    try {
      _localStream?.getTracks().forEach((track) => track.stop());
      await _localStream?.dispose();
      _localStream = null;

      await _peerConnection?.close();
      _peerConnection = null;

      _localRenderer.srcObject = null;
    } catch (e) {
      debugPrint('Error cleaning up camera sharing: $e');
    }
  }

  @override
  void dispose() {
    if (!_isClosed) {
      _isClosed = true;
      _socketService.stopCameraSession(targetId: widget.adminId);
    }
    _cleanupWebRTC();
    _localRenderer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) {
          await _stopSharing();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: const Color(0xFF1E293B),
          automaticallyImplyLeading: false,
          title: Row(
            children: [
              const Icon(Icons.videocam, color: Colors.redAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Sharing Camera (${_currentFacing == 'front' ? 'Front' : 'Back'})',
                  style: const TextStyle(fontSize: 16),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: Colors.redAccent.withValues(alpha: 0.18),
              child: Row(
                children: [
                  const Icon(Icons.shield, color: Colors.amberAccent, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${widget.adminName} is currently viewing your ${_currentFacing} camera.',
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _errorText != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _errorText!,
                          style: const TextStyle(color: Colors.redAccent),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : !_isInitialized
                      ? const Center(child: CircularProgressIndicator())
                      : RTCVideoView(
                          _localRenderer,
                          mirror: _currentFacing == 'front',
                          objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                        ),
            ),
            SafeArea(
              child: Container(
                padding: const EdgeInsets.all(16),
                color: const Color(0xFF1E293B),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF334155),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => _switchToFacing(
                        _currentFacing == 'front' ? 'back' : 'front',
                      ),
                      icon: const Icon(Icons.cameraswitch),
                      label: Text(_currentFacing == 'front' ? 'Switch to Back' : 'Switch to Front'),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => _stopSharing(),
                      icon: const Icon(Icons.stop_circle),
                      label: const Text('Stop Sharing'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
