import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../services/socket_service.dart';

class ConsentedCameraShareService extends ChangeNotifier {
  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  SocketService? _socketService;

  bool _isSharing = false;
  String _adminId = '';
  String _adminName = 'Admin';
  String _currentFacing = 'front';
  bool _remoteDescriptionSet = false;
  final List<RTCIceCandidate> _pendingCandidates = [];

  bool get isSharing => _isSharing;
  String get adminName => _adminName;
  String get currentFacing => _currentFacing;

  final Map<String, dynamic> _iceServers = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
    ],
  };

  Future<void> startSharing({
    required SocketService socketService,
    required String adminId,
    required String adminName,
  }) async {
    if (_isSharing) {
      await stopSharing(notifyPeer: false);
    }

    _socketService = socketService;
    _adminId = adminId;
    _adminName = adminName;
    _currentFacing = 'front';
    _remoteDescriptionSet = false;
    _pendingCandidates.clear();

    try {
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

      for (final track in _localStream!.getTracks()) {
        await _peerConnection!.addTrack(track, _localStream!);
      }

      _peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
        _socketService?.sendCameraIceCandidate(
          to: _adminId,
          candidate: candidate.toMap(),
        );
      };

      _socketService!.onCameraAnswer = (data) async {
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

      _socketService!.onCameraIceCandidate = (data) async {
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

      _socketService!.onCameraSwitchCommand = (data) async {
        final desiredFacing = (data['facing'] as String?) ?? 'front';
        await _switchToFacing(desiredFacing);
      };

      _socketService!.onCameraStopped = (_) async {
        await stopSharing(notifyPeer: false);
      };

      final offer = await _peerConnection!.createOffer();
      await _peerConnection!.setLocalDescription(offer);

      _socketService!.sendCameraOffer(
        to: _adminId,
        signal: {'sdp': offer.sdp, 'type': offer.type},
      );

      _isSharing = true;
      notifyListeners();
    } catch (e) {
      debugPrint('Error starting consented camera share: $e');
      await stopSharing(notifyPeer: true);
    }
  }

  Future<void> _switchToFacing(String desiredFacing) async {
    if (_localStream == null) return;
    final videoTracks = _localStream!.getVideoTracks();
    if (videoTracks.isEmpty) return;

    if (_currentFacing != desiredFacing) {
      await Helper.switchCamera(videoTracks.first);
      _currentFacing = desiredFacing;
      notifyListeners();
    }
    _socketService?.emitCameraSwitched(to: _adminId, facing: _currentFacing);
  }

  Future<void> stopSharing({bool notifyPeer = true}) async {
    if (notifyPeer && _adminId.isNotEmpty) {
      _socketService?.stopCameraSession(targetId: _adminId);
    }

    _socketService?.onCameraAnswer = null;
    _socketService?.onCameraIceCandidate = null;
    _socketService?.onCameraSwitchCommand = null;
    _socketService?.onCameraStopped = null;

    try {
      _localStream?.getTracks().forEach((t) => t.stop());
      await _localStream?.dispose();
      _localStream = null;

      await _peerConnection?.close();
      _peerConnection = null;
    } catch (e) {
      debugPrint('Error stopping consented camera share: $e');
    }

    _isSharing = false;
    _adminId = '';
    _remoteDescriptionSet = false;
    _pendingCandidates.clear();
    notifyListeners();
  }
}

class CompactCameraShareBanner extends StatelessWidget {
  final ConsentedCameraShareService service;

  const CompactCameraShareBanner({super.key, required this.service});

  @override
  Widget build(BuildContext context) {
    final facingLabel = service.currentFacing == 'front' ? 'Front' : 'Back';

    return Material(
      color: const Color(0xFF7F1D1D),
      child: SafeArea(
        bottom: false,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              const Icon(Icons.fiber_manual_record, color: Colors.redAccent, size: 12),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Camera live ($facingLabel) • ${service.adminName} viewing',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => service.stopSharing(notifyPeer: true),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white30),
                  ),
                  child: const Text(
                    'Stop',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
