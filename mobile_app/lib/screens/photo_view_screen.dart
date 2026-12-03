import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../services/share_service.dart';
import 'share_target_screen.dart';

class PhotoViewScreen extends StatelessWidget {
  final String imageUrl;
  final bool isViewOnce;
  final Future<void> Function()? onHide;
  final Future<void> Function()? onDelete;

  const PhotoViewScreen({
    super.key,
    required this.imageUrl,
    this.isViewOnce = false,
    this.onHide,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        title: isViewOnce
            ? const Text(
                'View Once Photo',
                style: TextStyle(color: Colors.white, fontSize: 16),
              )
            : null,
        actions: [
          if (onHide != null)
            IconButton(
              icon: const Icon(Icons.visibility_off, color: Colors.amberAccent),
              tooltip: 'Hide Photo',
              onPressed: () async {
                final nav = Navigator.of(context);
                await onHide!();
                nav.pop();
              },
            ),
          if (onDelete != null)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
              tooltip: 'Delete Photo',
              onPressed: () async {
                final nav = Navigator.of(context);
                await onDelete!();
                nav.pop();
              },
            ),
          if (!isViewOnce)
            IconButton(
              icon: const Icon(Icons.forward, color: Colors.white),
              tooltip: 'Forward to Users',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ShareTargetScreen(
                      payload: SharedPayload(
                        type: 'remote_image',
                        remoteImageUrl: imageUrl,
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
                'View Once: This photo cannot be reopened after you close it.',
                style: TextStyle(color: Colors.amberAccent, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ),
          Expanded(
            child: Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.0,
                child: CachedNetworkImage(
                  imageUrl: imageUrl,
                  fit: BoxFit.contain,
                  placeholder: (_, __) => const CircularProgressIndicator(),
                  errorWidget: (_, __, ___) => const Icon(
                    Icons.broken_image,
                    color: Colors.white54,
                    size: 64,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
