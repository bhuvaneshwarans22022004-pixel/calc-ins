import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/message_model.dart';
import '../screens/photo_view_screen.dart';
import '../screens/share_target_screen.dart';
import '../services/share_service.dart';
import 'insta_preview_card.dart';

class MessageBubble extends StatelessWidget {
  final MessageModel message;
  final bool isMe;

  const MessageBubble({
    super.key,
    required this.message,
    required this.isMe,
  });

  void _forwardMessage(BuildContext context) {
    SharedPayload? payload;
    if (message.messageType == 'IMAGE' && message.mediaUrl.isNotEmpty) {
      payload = SharedPayload(
        type: 'remote_image',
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

  @override
  Widget build(BuildContext context) {
    final timeStr = DateFormat('hh:mm a').format(message.createdAt.toLocal());

    Widget messageContent;

    if (message.messageType == 'IMAGE' && message.mediaUrl.isNotEmpty) {
      messageContent = GestureDetector(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PhotoViewScreen(imageUrl: message.mediaUrl),
            ),
          );
        },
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
    } else if (message.messageType == 'INSTA_LINK' && message.instaData != null) {
      messageContent = InstaPreviewCard(instaData: message.instaData!);
    } else {
      // TEXT message
      messageContent = Text(
        message.content,
        style: TextStyle(
          color: isMe ? Colors.white : Colors.black87,
          fontSize: 15,
        ),
      );
    }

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
              if (isMe &&
                  (message.messageType == 'IMAGE' ||
                      message.messageType == 'INSTA_LINK'))
                IconButton(
                  icon: Icon(Icons.forward, size: 18, color: Colors.grey[400]),
                  tooltip: 'Forward',
                  onPressed: () => _forwardMessage(context),
                ),
              Flexible(
                child: GestureDetector(
                  onLongPress: () => _forwardMessage(context),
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
              if (!isMe &&
                  (message.messageType == 'IMAGE' ||
                      message.messageType == 'INSTA_LINK'))
                IconButton(
                  icon: Icon(Icons.forward, size: 18, color: Colors.grey[400]),
                  tooltip: 'Forward',
                  onPressed: () => _forwardMessage(context),
                ),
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
