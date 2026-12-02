import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:provider/provider.dart';
import '../models/user_model.dart';
import '../services/socket_service.dart';

class AdminCameraViewerScreen extends StatefulWidget {
  final UserModel targetUser;

  const AdminCameraViewerScreen({
    super.key,
    required this.targetUser,
  });

  @override
  State<AdminCameraViewerScreen> createState() => _AdminCameraViewerScreenState();
}

class _AdminCameraViewerScreenState extends State<AdminCameraViewerScreen> {
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();
  RTCPeerConnection? _peerConnection;
  late SocketService _socketService;

  String _activeFacing = 'front';
  bool _isConnected = false;
  bool _isClosed = false;
  bool _remoteDescriptionSet = false;
  final List<RTCIceCandidate> _pendingCandidates = [];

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
    WidgetsBinding.instance.addPostFrameCallback((_) => _initViewer());
  }

  Future<void> _initViewer() async {
    await _remoteRenderer.initialize();

    _peerConnection = await createPeerConnection(_iceServers, {
      'mandatory': {},
      'optional': [
        {'DtlsSrtpKeyAgreement': true},
      ],
    });

    _peerConnection!.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty) {
        _remoteRenderer.srcObject = event.streams[0];
        if (mounted) {
          setState(() => _isConnected = true);
        }
      }
    };

    _peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
      _socketService.sendCameraIceCandidate(
        to: widget.targetUser.id,
        candidate: candidate.toMap(),
      );
    };

    _socketService.onCameraOffer = (data) async {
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

        final answer = await _peerConnection!.createAnswer();
        await _peerConnection!.setLocalDescription(answer);

        _socketService.sendCameraAnswer(
          to: widget.targetUser.id,
          signal: {'sdp': answer.sdp, 'type': answer.type},
        );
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

    _socketService.onCameraSwitched = (data) {
      final facing = (data['facing'] as String?) ?? 'front';
      if (mounted) {
        setState(() => _activeFacing = facing);
      }
    };

    _socketService.onCameraStopped = (_) {
      if (mounted && !_isClosed) {
        _isClosed = true;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${widget.targetUser.username} stopped camera sharing')),
        );
        Navigator.of(context).pop();
      }
    };
  }

  void _requestSwitch(String facing) {
    _socketService.switchRemoteCamera(
      targetUserId: widget.targetUser.id,
      facing: facing,
    );
    setState(() => _activeFacing = facing);
  }

  Future<void> _stopViewing() async {
    if (_isClosed) return;
    _isClosed = true;
    _socketService.stopCameraSession(targetId: widget.targetUser.id);
    await _cleanup();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _cleanup() async {
    _socketService.onCameraOffer = null;
    _socketService.onCameraIceCandidate = null;
    _socketService.onCameraSwitched = null;
    _socketService.onCameraStopped = null;

    try {
      await _peerConnection?.close();
      _peerConnection = null;
      _remoteRenderer.srcObject = null;
    } catch (e) {
      debugPrint('Error closing admin camera viewer: $e');
    }
  }

  @override
  void dispose() {
    if (!_isClosed) {
      _isClosed = true;
      _socketService.stopCameraSession(targetId: widget.targetUser.id);
    }
    _cleanup();
    _remoteRenderer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) {
          await _stopViewing();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: const Color(0xFF1E293B),
          automaticallyImplyLeading: false,
          title: Row(
            children: [
              const Icon(Icons.visibility, color: Colors.greenAccent, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${widget.targetUser.username} • ${_activeFacing == 'front' ? 'Front' : 'Back'} Camera',
                  style: const TextStyle(fontSize: 16),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            Expanded(
              child: _isConnected && _remoteRenderer.srcObject != null
                  ? RTCVideoView(
                      _remoteRenderer,
                      objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
                    )
                  : Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const CircularProgressIndicator(color: Color(0xFF6366F1)),
                          const SizedBox(height: 16),
                          Text(
                            'Connecting to ${widget.targetUser.username}\'s camera...',
                            style: TextStyle(color: Colors.grey[300]),
                          ),
                        ],
                      ),
                    ),
            ),
            SafeArea(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                color: const Color(0xFF1E293B),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _activeFacing == 'front'
                            ? const Color(0xFF6366F1)
                            : const Color(0xFF334155),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => _requestSwitch('front'),
                      icon: const Icon(Icons.camera_front),
                      label: const Text('Front'),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _activeFacing == 'back'
                            ? const Color(0xFF6366F1)
                            : const Color(0xFF334155),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => _requestSwitch('back'),
                      icon: const Icon(Icons.camera_rear),
                      label: const Text('Back'),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _stopViewing,
                      icon: const Icon(Icons.stop),
                      label: const Text('Stop'),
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
