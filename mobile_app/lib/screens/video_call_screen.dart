import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:provider/provider.dart';
import '../services/webrtc_service.dart';
import '../services/socket_service.dart';
import '../services/auth_service.dart';

class VideoCallScreen extends StatefulWidget {
  final String targetUserId;
  final String targetUserName;
  final bool isCaller;
  final Map<String, dynamic>? incomingSignal;
  final String conversationId;

  const VideoCallScreen({
    super.key,
    required this.targetUserId,
    required this.targetUserName,
    this.isCaller = true,
    this.incomingSignal,
    required this.conversationId,
  });

  @override
  State<VideoCallScreen> createState() => _VideoCallScreenState();
}

class _VideoCallScreenState extends State<VideoCallScreen> {
  late WebRTCService _webrtcService;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initCall());
  }

  Future<void> _initCall() async {
    final socketService = context.read<SocketService>();
    final auth = context.read<AuthService>();
    _webrtcService = WebRTCService(socketService: socketService);
    await _webrtcService.initializeRenderers();

    // Listen for call ended or failed events
    socketService.onCallEnded = () {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Call ended')),
        );
        Navigator.of(context).pop();
      }
    };

    socketService.onCallFailed = (data) {
      if (mounted) {
        final reason = (data['reason'] as String?) ?? 'Call failed';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(reason)),
        );
        Navigator.of(context).pop();
      }
    };

    if (widget.isCaller) {
      final currentUserId = auth.currentUser?.id ?? '';
      final currentUserName = auth.currentUser?.username ?? 'Me';
      await _webrtcService.startCall(
        targetUserId: widget.targetUserId,
        currentUserId: currentUserId,
        currentUserName: currentUserName,
        conversationId: widget.conversationId,
      );
    } else if (widget.incomingSignal != null) {
      await _webrtcService.answerCall(
        callerId: widget.targetUserId,
        incomingSignal: widget.incomingSignal!,
      );
    }

    if (mounted) {
      setState(() => _isInitialized = true);
    }
  }

  @override
  void dispose() {
    _webrtcService.disposeConnection();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final navigator = Navigator.of(context);
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) async {
        if (!didPop) {
          await _webrtcService.hangUp();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            // Remote Video (Full Screen)
            _isInitialized && _webrtcService.remoteRenderer.srcObject != null
                ? RTCVideoView(
                    _webrtcService.remoteRenderer,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  )
                : Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircleAvatar(
                          radius: 50,
                          backgroundColor: Colors.indigo,
                          child: Text(
                            widget.targetUserName.isNotEmpty
                                ? widget.targetUserName[0].toUpperCase()
                                : '?',
                            style: const TextStyle(fontSize: 40, color: Colors.white),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          widget.targetUserName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          widget.isCaller ? 'Calling...' : 'Connecting...',
                          style: TextStyle(color: Colors.grey[400], fontSize: 16),
                        ),
                      ],
                    ),
                  ),

            // Local Video (Floating Picture-in-Picture)
            if (_isInitialized && _webrtcService.localRenderer.srcObject != null)
              Positioned(
                right: 20,
                top: 50,
                width: 110,
                height: 160,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white30, width: 2),
                    boxShadow: const [
                      BoxShadow(color: Colors.black54, blurRadius: 6),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: RTCVideoView(
                    _webrtcService.localRenderer,
                    mirror: true,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  ),
                ),
              ),

            // Top Bar with Call Info
            Positioned(
              top: 40,
              left: 20,
              child: SafeArea(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.lock, color: Colors.greenAccent, size: 14),
                      const SizedBox(width: 6),
                      Text(
                        'End-to-End Encrypted',
                        style: TextStyle(color: Colors.grey[300], fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Bottom Controls Bar
            Positioned(
              bottom: 30,
              left: 0,
              right: 0,
              child: SafeArea(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    // Mic Mute Toggle
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: _webrtcService.isMuted ? Colors.white : Colors.white24,
                      child: IconButton(
                        icon: Icon(
                          _webrtcService.isMuted ? Icons.mic_off : Icons.mic,
                          color: _webrtcService.isMuted ? Colors.black : Colors.white,
                        ),
                        onPressed: () {
                          setState(() {
                            _webrtcService.toggleMute();
                          });
                        },
                      ),
                    ),

                    // Camera On/Off Toggle
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: _webrtcService.isVideoOff ? Colors.white : Colors.white24,
                      child: IconButton(
                        icon: Icon(
                          _webrtcService.isVideoOff ? Icons.videocam_off : Icons.videocam,
                          color: _webrtcService.isVideoOff ? Colors.black : Colors.white,
                        ),
                        onPressed: () {
                          setState(() {
                            _webrtcService.toggleVideo();
                          });
                        },
                      ),
                    ),

                    // Switch Camera (Front / Back)
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: Colors.white24,
                      child: IconButton(
                        icon: const Icon(Icons.cameraswitch, color: Colors.white),
                        onPressed: () {
                          _webrtcService.switchCamera();
                        },
                      ),
                    ),

                    // Hangup Call Button
                    CircleAvatar(
                      radius: 30,
                      backgroundColor: Colors.redAccent,
                      child: IconButton(
                        icon: const Icon(Icons.call_end, color: Colors.white, size: 28),
                        onPressed: () async {
                          await _webrtcService.hangUp();
                          navigator.pop();
                        },
                      ),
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
