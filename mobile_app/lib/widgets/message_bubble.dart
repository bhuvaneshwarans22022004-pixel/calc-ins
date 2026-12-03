import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/message_model.dart';
import '../screens/photo_view_screen.dart';
import '../screens/share_target_screen.dart';
import '../screens/video_player_screen.dart';
import '../services/share_service.dart';
import 'insta_preview_card.dart';

class MessageBubble extends StatelessWidget {
  final MessageModel message;
  final bool isMe;
  final Future<void> Function(MessageModel message)? onHideMedia;
  final Future<void> Function(MessageModel message)? onMarkViewOnceViewed;

  const MessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    this.onHideMedia,
    this.onMarkViewOnceViewed,
  });

  bool get _isMedia =>
      message.messageType == 'IMAGE' || message.messageType == 'VIDEO';

  void _forwardMessage(BuildContext context) {
    if (message.isHidden || message.isViewOnce) return;

    SharedPayload? payload;
    if (message.messageType == 'IMAGE' && message.mediaUrl.isNotEmpty) {
      payload = SharedPayload(
        type: 'remote_image',
        remoteImageUrl: message.mediaUrl,
      );
    } else if (message.messageType == 'VIDEO' && message.mediaUrl.isNotEmpty) {
      payload = SharedPayload(
        type: 'remote_video',
        remoteImageUrl: message.mediaUrl,
      );
    } else if (message.messageType == 'INSTA_LINK' &&
        message.instaData != null &&
        message.instaData!.url.isNotEmpty) {
      payload = SharedPayload(
        type: 'text',
        text: message.instaData!.url,
      );
    } else if (message.content.trim().isNotEmpty) {
      payload = SharedPayload(
        type: 'text',
        text: message.content,
      );
    }

    if (payload != null) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ShareTargetScreen(payload: payload!)),
      );
    }
  }

  Future<void> _openMedia(BuildContext context) async {
    if (message.isHidden || message.mediaUrl.isEmpty) return;

    if (message.isViewOnce) {
      if (message.isViewed) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This View Once media has already been opened')),
        );
        return;
      }
      if (isMe) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sent as View Once — only recipient can open it once')),
        );
        return;
      }
      // Capture mediaUrl before marking viewed in case state updates
      final url = message.mediaUrl;
      await onMarkViewOnceViewed?.call(message);
      if (!context.mounted) return;
      _pushMediaViewer(context, url, isViewOnce: true);
      return;
    }

    _pushMediaViewer(context, message.mediaUrl, isViewOnce: false);
  }

  void _pushMediaViewer(BuildContext context, String url, {required bool isViewOnce}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => message.messageType == 'VIDEO'
            ? VideoPlayerScreen(
                videoUrl: url,
                isViewOnce: isViewOnce,
                onHide: onHideMedia != null ? () => onHideMedia!(message) : null,
              )
            : PhotoViewScreen(
                imageUrl: url,
                isViewOnce: isViewOnce,
                onHide: onHideMedia != null ? () => onHideMedia!(message) : null,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final timeStr = DateFormat('hh:mm a').format(message.createdAt.toLocal());

    Widget messageContent;
    bool showActionButtons = false;
    bool canForward = false;

    if (_isMedia && message.isHidden) {
      messageContent = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.visibility_off,
            size: 18,
            color: isMe ? Colors.white70 : Colors.black54,
          ),
          const SizedBox(width: 8),
          Text(
            'Media hidden',
            style: TextStyle(
              color: isMe ? Colors.white70 : Colors.black54,
              fontStyle: FontStyle.italic,
              fontSize: 14,
            ),
          ),
        ],
      );
    } else if (_isMedia && message.isViewOnce && message.isViewed) {
      messageContent = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.timer_off_outlined,
            size: 18,
            color: isMe ? Colors.white70 : Colors.black54,
          ),
          const SizedBox(width: 8),
          Text(
            'Opened (View Once)',
            style: TextStyle(
              color: isMe ? Colors.white70 : Colors.black54,
              fontStyle: FontStyle.italic,
              fontSize: 14,
            ),
          ),
        ],
      );
    } else if (_isMedia && message.isViewOnce && !message.isViewed) {
      showActionButtons = true;
      canForward = false;
      final isVideo = message.messageType == 'VIDEO';
      messageContent = InkWell(
        onTap: () => _openMedia(context),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.looks_one_rounded,
              color: isMe ? Colors.amberAccent : const Color(0xFF6366F1),
              size: 24,
            ),
            const SizedBox(width: 8),
            Text(
              isVideo ? 'View Once Video' : 'View Once Photo',
              style: TextStyle(
                color: isMe ? Colors.white : Colors.black87,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ],
        ),
      );
    } else if (message.messageType == 'IMAGE' && message.mediaUrl.isNotEmpty) {
      showActionButtons = true;
      canForward = true;
      messageContent = GestureDetector(
        onTap: () => _openMedia(context),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: CachedNetworkImage(
            imageUrl: message.mediaUrl,
            width: 240,
            fit: BoxFit.cover,
            placeholder: (context, url) => Container(
              height: 180,
              width: 240,
              color: Colors.grey[850],
              child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
            errorWidget: (context, url, error) => Container(
              height: 120,
              width: 240,
              color: Colors.grey[850],
              child: const Center(
                child: Icon(Icons.broken_image, color: Colors.white54, size: 36),
              ),
            ),
          ),
        ),
      );
    } else if (message.messageType == 'VIDEO' && message.mediaUrl.isNotEmpty) {
      showActionButtons = true;
      canForward = true;
      messageContent = InkWell(
        onTap: () => _openMedia(context),
        child: Container(
          width: 220,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.black26,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              const CircleAvatar(
                backgroundColor: Colors.white24,
                child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Video',
                      style: TextStyle(
                        color: isMe ? Colors.white : Colors.black87,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      'Tap to play',
                      style: TextStyle(
                        color: isMe ? Colors.white70 : Colors.black54,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    } else if (message.messageType == 'INSTA_LINK' && message.instaData != null) {
      canForward = true;
      messageContent = InstaPreviewCard(instaData: message.instaData!);
    } else {
      messageContent = Text(
        message.content,
        style: TextStyle(
          color: isMe ? Colors.white : Colors.black87,
          fontSize: 15,
        ),
      );
    }

    final actionWidgets = <Widget>[
      if (showActionButtons && onHideMedia != null)
        IconButton(
          icon: const Icon(Icons.visibility_off, size: 18, color: Colors.amberAccent),
          tooltip: 'Hide for both users',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          onPressed: () => onHideMedia!(message),
        ),
      if (canForward)
        IconButton(
          icon: Icon(Icons.forward, size: 18, color: Colors.grey[400]),
          tooltip: 'Forward',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          onPressed: () => _forwardMessage(context),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        crossAxisAlignment:
            isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (isMe) ...actionWidgets,
              Flexible(
                child: GestureDetector(
                  onLongPress: canForward ? () => _forwardMessage(context) : null,
                  child: Container(
                    padding: message.messageType == 'INSTA_LINK'
                        ? EdgeInsets.zero
                        : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: message.messageType == 'INSTA_LINK'
                          ? Colors.transparent
                          : isMe
                              ? const Color(0xFF6366F1)
                              : const Color(0xFFE5E7EB),
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(16),
                        topRight: const Radius.circular(16),
                        bottomLeft: Radius.circular(isMe ? 16 : 4),
                        bottomRight: Radius.circular(isMe ? 4 : 16),
                      ),
                    ),
                    child: messageContent,
                  ),
                ),
              ),
              if (!isMe) ...actionWidgets,
            ],
          ),
          const SizedBox(height: 2),
          Text(
            timeStr,
            style: TextStyle(
              color: Colors.grey[500],
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}
