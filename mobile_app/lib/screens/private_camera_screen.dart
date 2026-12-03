import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

class PrivateCaptureResult {
  final String path;
  final String mediaType; // 'IMAGE' or 'VIDEO'
  final bool isViewOnce;

  PrivateCaptureResult({
    required this.path,
    required this.mediaType,
    required this.isViewOnce,
  });
}

class PrivateCameraScreen extends StatefulWidget {
  final bool initialVideoMode;
  final bool initialViewOnce;

  const PrivateCameraScreen({
    super.key,
    this.initialVideoMode = false,
    this.initialViewOnce = false,
  });

  @override
  State<PrivateCameraScreen> createState() => _PrivateCameraScreenState();
}

class _PrivateCameraScreenState extends State<PrivateCameraScreen> {
  static const MethodChannel _channel = MethodChannel('com.chatcall.app/share');

  final RTCVideoRenderer _renderer = RTCVideoRenderer();
  MediaStream? _stream;
  MediaRecorder? _recorder;

  late bool _isVideoMode;
  late bool _isViewOnce;
  bool _isInitialized = false;
  bool _isFrontCamera = false;
  bool _isRecording = false;
  bool _isProcessing = false;
  String? _capturedImagePath;
  String? _activeVideoPath;
  String? _errorText;

  Timer? _recordTimer;
  int _recordSeconds = 0;

  @override
  void initState() {
    super.initState();
    _isVideoMode = widget.initialVideoMode;
    _isViewOnce = widget.initialViewOnce;
    WidgetsBinding.instance.addPostFrameCallback((_) => _initCamera());
  }

  Future<String> _getPrivateDir() async {
    try {
      final path = await _channel.invokeMethod<String>('getPrivateCameraDir');
      if (path != null && path.isNotEmpty) return path;
    } catch (_) {}
    final fallback = Directory('${Directory.systemTemp.path}/private_camera');
    if (!fallback.existsSync()) fallback.createSync(recursive: true);
    return fallback.path;
  }

  Future<void> _initCamera() async {
    try {
      await _renderer.initialize();
      await _startStream();
      if (mounted) {
        setState(() => _isInitialized = true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorText = 'Could not open camera: $e');
      }
    }
  }

  Future<void> _startStream() async {
    _stream?.getTracks().forEach((t) => t.stop());
    await _stream?.dispose();

    _stream = await navigator.mediaDevices.getUserMedia({
      'audio': _isVideoMode,
      'video': {
        'facingMode': _isFrontCamera ? 'user' : 'environment',
        'width': {'ideal': 1280},
        'height': {'ideal': 720},
      },
    });
    _renderer.srcObject = _stream;
  }

  Future<void> _flipCamera() async {
    if (_isRecording || _stream == null) return;
    final videoTracks = _stream!.getVideoTracks();
    if (videoTracks.isNotEmpty) {
      await Helper.switchCamera(videoTracks.first);
      setState(() => _isFrontCamera = !_isFrontCamera);
    }
  }

  Future<void> _switchMode(bool videoMode) async {
    if (_isRecording || _isVideoMode == videoMode) return;
    setState(() {
      _isVideoMode = videoMode;
      _isInitialized = false;
    });
    await _startStream();
    if (mounted) {
      setState(() => _isInitialized = true);
    }
  }

  Future<void> _capturePhoto() async {
    if (_isProcessing || _stream == null) return;
    final videoTracks = _stream!.getVideoTracks();
    if (videoTracks.isEmpty) return;

    setState(() => _isProcessing = true);
    try {
      final buffer = await videoTracks.first.captureFrame();
      final bytes = buffer.asUint8List();
      final dir = await _getPrivateDir();
      final outPath = '$dir/priv_photo_${DateTime.now().millisecondsSinceEpoch}.png';
      final file = File(outPath);
      await file.writeAsBytes(bytes, flush: true);

      if (mounted) {
        setState(() {
          _capturedImagePath = outPath;
          _isProcessing = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Capture failed: $e')),
        );
      }
    }
  }

  Future<void> _toggleVideoRecording() async {
    if (_stream == null || _isProcessing) return;

    if (!_isRecording) {
      final videoTracks = _stream!.getVideoTracks();
      if (videoTracks.isEmpty) return;

      final dir = await _getPrivateDir();
      final outPath = '$dir/priv_video_${DateTime.now().millisecondsSinceEpoch}.mp4';
      _activeVideoPath = outPath;

      final recorder = MediaRecorder();
      _recorder = recorder;

      try {
        await recorder.start(
          outPath,
          videoTrack: videoTracks.first,
          audioChannel: _stream!.getAudioTracks().isNotEmpty
              ? RecorderAudioChannel.INPUT
              : null,
        );
        _recordSeconds = 0;
        _recordTimer?.cancel();
        _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) {
            setState(() => _recordSeconds++);
          }
        });
        setState(() => _isRecording = true);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Recording failed: $e')),
          );
        }
      }
    } else {
      setState(() => _isProcessing = true);
      _recordTimer?.cancel();
      try {
        await _recorder?.stop();
      } catch (_) {}
      _recorder = null;

      if (mounted) {
        setState(() {
          _isRecording = false;
          _isProcessing = false;
        });

        final path = _activeVideoPath;
        if (path != null && File(path).existsSync()) {
          Navigator.of(context).pop(
            PrivateCaptureResult(
              path: path,
              mediaType: 'VIDEO',
              isViewOnce: _isViewOnce,
            ),
          );
        }
      }
    }
  }

  void _retakePhoto() {
    if (_capturedImagePath != null) {
      try {
        File(_capturedImagePath!).deleteSync();
      } catch (_) {}
    }
    setState(() => _capturedImagePath = null);
  }

  void _confirmPhoto() {
    if (_capturedImagePath == null) return;
    Navigator.of(context).pop(
      PrivateCaptureResult(
        path: _capturedImagePath!,
        mediaType: 'IMAGE',
        isViewOnce: _isViewOnce,
      ),
    );
  }

  String _formatTimer(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    if (_isRecording) {
      _recorder?.stop();
    }
    _stream?.getTracks().forEach((t) => t.stop());
    _stream?.dispose();
    _renderer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Photo review screen after capture
    if (_capturedImagePath != null) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          leading: IconButton(
            icon: const Icon(Icons.close, color: Colors.white),
            onPressed: _retakePhoto,
          ),
          title: const Text('Private Photo', style: TextStyle(color: Colors.white)),
          actions: [
            IconButton(
              icon: Icon(
                Icons.looks_one_rounded,
                color: _isViewOnce ? Colors.amberAccent : Colors.white54,
              ),
              tooltip: 'Toggle View Once',
              onPressed: () => setState(() => _isViewOnce = !_isViewOnce),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: Center(
                child: Image.file(
                  File(_capturedImagePath!),
                  fit: BoxFit.contain,
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton.icon(
                      onPressed: _retakePhoto,
                      icon: const Icon(Icons.refresh, color: Colors.white70),
                      label: const Text('Retake', style: TextStyle(color: Colors.white70)),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF6366F1),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      ),
                      onPressed: _confirmPhoto,
                      icon: const Icon(Icons.send),
                      label: Text(_isViewOnce ? 'Send View Once' : 'Send Photo'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // Live Camera Preview
            Positioned.fill(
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
                          _renderer,
                          mirror: _isFrontCamera,
                          objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                        ),
            ),

            // Top Controls
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const Spacer(),
                  if (_isRecording)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.redAccent,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.fiber_manual_record, color: Colors.white, size: 14),
                          const SizedBox(width: 6),
                          Text(
                            _formatTimer(_recordSeconds),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.lock, color: Colors.greenAccent, size: 14),
                          SizedBox(width: 6),
                          Text(
                            'Private • Not saved to Gallery',
                            style: TextStyle(color: Colors.white, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  const Spacer(),
                  CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: IconButton(
                      icon: Icon(
                        Icons.looks_one_rounded,
                        color: _isViewOnce ? Colors.amberAccent : Colors.white70,
                      ),
                      tooltip: 'View Once',
                      onPressed: () => setState(() => _isViewOnce = !_isViewOnce),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: IconButton(
                      icon: const Icon(Icons.cameraswitch, color: Colors.white),
                      onPressed: _flipCamera,
                    ),
                  ),
                ],
              ),
            ),

            // Bottom Mode Toggle + Shutter
            Positioned(
              bottom: 24,
              left: 0,
              right: 0,
              child: Column(
                children: [
                  if (!_isRecording)
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GestureDetector(
                            onTap: () => _switchMode(false),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                              decoration: BoxDecoration(
                                color: !_isVideoMode ? Colors.white : Colors.transparent,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                'Photo',
                                style: TextStyle(
                                  color: !_isVideoMode ? Colors.black : Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => _switchMode(true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                              decoration: BoxDecoration(
                                color: _isVideoMode ? Colors.white : Colors.transparent,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                'Video',
                                style: TextStyle(
                                  color: _isVideoMode ? Colors.black : Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 18),
                  GestureDetector(
                    onTap: _isInitialized
                        ? (_isVideoMode ? _toggleVideoRecording : _capturePhoto)
                        : null,
                    child: Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 4),
                      ),
                      alignment: Alignment.center,
                      child: _isProcessing
                          ? const CircularProgressIndicator(color: Colors.white)
                          : Container(
                              width: _isRecording ? 32 : 60,
                              height: _isRecording ? 32 : 60,
                              decoration: BoxDecoration(
                                color: _isVideoMode ? Colors.redAccent : Colors.white,
                                borderRadius: BorderRadius.circular(_isRecording ? 8 : 30),
                              ),
                            ),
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
}
