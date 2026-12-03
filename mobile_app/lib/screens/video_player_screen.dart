import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/share_service.dart';
import 'share_target_screen.dart';

class VideoPlayerScreen extends StatelessWidget {
  final String videoUrl;
  final bool isViewOnce;
  final Future<void> Function()? onHide;
  final Future<void> Function()? onDelete;

  const VideoPlayerScreen({
    super.key,
    required this.videoUrl,
    this.isViewOnce = false,
    this.onHide,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          isViewOnce ? 'View Once Video' : 'Video',
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
        actions: [
          if (onHide != null)
            IconButton(
              icon: const Icon(Icons.visibility_off, color: Colors.amberAccent),
              tooltip: 'Hide Video',
              onPressed: () async {
                final nav = Navigator.of(context);
                await onHide!();
                nav.pop();
              },
            ),
          if (onDelete != null)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
              tooltip: 'Delete Video',
              onPressed: () async {
                final nav = Navigator.of(context);
                await onDelete!();
                nav.pop();
              },
            ),
          if (!isViewOnce)
            IconButton(
              icon: const Icon(Icons.forward, color: Colors.white),
              tooltip: 'Forward Video',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ShareTargetScreen(
                      payload: SharedPayload(
                        type: 'remote_video',
                        remoteImageUrl: videoUrl,
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
      body: Column(
        children: [
          if (isViewOnce)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: Colors.amber.withValues(alpha: 0.2),
              child: const Text(
                'View Once: This video cannot be reopened after you close it.',
                style: TextStyle(color: Colors.amberAccent, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ),
          Expanded(
            child: isAndroid
                ? AndroidView(
                    viewType: 'com.chatcall.app/native_video_view',
                    creationParams: {'url': videoUrl},
                    creationParamsCodec: const StandardMessageCodec(),
                  )
                : Center(
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final uri = Uri.parse(videoUrl);
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      },
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Open Video in Player'),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
