import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/message_model.dart';
import 'insta_preview_card.dart';

class MessageBubble extends StatelessWidget {
  final MessageModel message;
  final bool isMe;

  const MessageBubble({
    super.key,
    required this.message,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    final timeStr = DateFormat('hh:mm a').format(message.createdAt.toLocal());

    Widget messageContent;

    if (message.messageType == 'IMAGE' && message.mediaUrl.isNotEmpty) {
      messageContent = ClipRRect(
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
          Container(
            padding: message.messageType == 'INSTA_LINK'
                ? EdgeInsets.zero
                : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: message.messageType == 'INSTA_LINK'
                  ? Colors.transparent
                  : isMe
                      ? const Color(0xFF6366F1) // Indigo/Purple primary
                      : const Color(0xFFE5E7EB), // Soft Gray
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: Radius.circular(isMe ? 16 : 4),
                bottomRight: Radius.circular(isMe ? 4 : 16),
              ),
            ),
            child: messageContent,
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

