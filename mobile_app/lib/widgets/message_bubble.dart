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
  final bool isSelectionMode;
  final bool isSelected;
  final VoidCallback? onToggleSelect;
  final Future<void> Function(MessageModel message)? onHideMedia;
  final Future<void> Function(MessageModel message)? onUnhideMedia;
  final Future<void> Function(MessageModel message)? onDeleteMessage;
  final Future<void> Function(MessageModel message)? onMarkViewOnceViewed;

  const MessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    this.isSelectionMode = false,
    this.isSelected = false,
    this.onToggleSelect,
    this.onHideMedia,
    this.onUnhideMedia,
    this.onDeleteMessage,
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
    if (isSelectionMode) {
      onToggleSelect?.call();
      return;
    }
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
                onDelete: onDeleteMessage != null ? () => onDeleteMessage!(message) : null,
              )
            : PhotoViewScreen(
                imageUrl: url,
                isViewOnce: isViewOnce,
                onHide: onHideMedia != null ? () => onHideMedia!(message) : null,
                onDelete: onDeleteMessage != null ? () => onDeleteMessage!(message) : null,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final timeStr = DateFormat('hh:mm a').format(message.createdAt.toLocal());

    Widget messageContent;
    bool showHideButton = false;
    bool canForward = false;
    bool isFullCard = false;

    if (_isMedia && message.isHidden) {
      messageContent = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.visibility_off, size: 16, color: Colors.white70),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Media hidden',
                style: TextStyle(
                  color: Colors.white70,
                  fontStyle: FontStyle.italic,
                  fontSize: 14,
                ),
              ),
              if (message.hiddenBy != null)
                Text(
                  'by ${message.hiddenBy!.username}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.55),
                    fontSize: 11,
                  ),
                ),
            ],
          ),
          if (onUnhideMedia != null) ...[
            const SizedBox(width: 10),
            InkWell(
              onTap: isSelectionMode ? onToggleSelect : () => onUnhideMedia!(message),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.amberAccent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.6)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.visibility_rounded, size: 14, color: Colors.amberAccent),
                    SizedBox(width: 4),
                    Text(
                      'Unhide',
                      style: TextStyle(
                        color: Colors.amberAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      );
    } else if (_isMedia && message.isViewOnce && message.isViewed) {
      messageContent = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.timer_off_outlined, size: 16, color: Colors.white70),
          ),
          const SizedBox(width: 8),
          const Text(
            'Opened (View Once)',
            style: TextStyle(
              color: Colors.white70,
              fontStyle: FontStyle.italic,
              fontSize: 14,
            ),
          ),
        ],
      );
    } else if (_isMedia && message.isViewOnce && !message.isViewed) {
      showHideButton = true;
      canForward = false;
      final isVideo = message.messageType == 'VIDEO';
      messageContent = InkWell(
        onTap: () => _openMedia(context),
        borderRadius: BorderRadius.circular(12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: Colors.amberAccent.withValues(alpha: 0.18),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.6)),
              ),
              child: const Icon(
                Icons.looks_one_rounded,
                color: Colors.amberAccent,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isVideo ? 'View Once Video' : 'View Once Photo',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                Text(
                  isMe ? 'Sent • Waiting to open' : 'Tap to view once',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    } else if (message.messageType == 'IMAGE' && message.mediaUrl.isNotEmpty) {
      showHideButton = true;
      canForward = true;
      isFullCard = true;
      messageContent = GestureDetector(
        onTap: () => _openMedia(context),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            children: [
              CachedNetworkImage(
                imageUrl: message.mediaUrl,
                width: 245,
                height: 210,
                fit: BoxFit.cover,
                placeholder: (context, url) => Container(
                  height: 210,
                  width: 245,
                  color: const Color(0xFF1E293B),
                  child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                ),
                errorWidget: (context, url, error) => Container(
                  height: 150,
                  width: 245,
                  color: const Color(0xFF1E293B),
                  child: const Center(
                    child: Icon(Icons.broken_image, color: Colors.white54, size: 36),
                  ),
                ),
              ),
              Positioned(
                bottom: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    timeStr,
                    style: const TextStyle(color: Colors.white, fontSize: 10),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } else if (message.messageType == 'VIDEO' && message.mediaUrl.isNotEmpty) {
      showHideButton = true;
      canForward = true;
      isFullCard = true;
      messageContent = InkWell(
        onTap: () => _openMedia(context),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 240,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.4)),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                  ),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 28),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Video Message',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Tap to play privately',
                      style: TextStyle(color: Colors.white60, fontSize: 12),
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
      isFullCard = true;
      messageContent = InstaPreviewCard(instaData: message.instaData!);
    } else {
      messageContent = Text(
        message.content,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 15,
          height: 1.35,
        ),
      );
    }

    final actionButtons = <Widget>[
      if (showHideButton && onHideMedia != null && !isSelectionMode)
        _ActionChipButton(
          icon: Icons.visibility_off_rounded,
          color: Colors.amberAccent,
          tooltip: 'Hide for both users',
          onTap: () => onHideMedia!(message),
        ),
      if (canForward && !isSelectionMode) ...[
        const SizedBox(height: 4),
        _ActionChipButton(
          icon: Icons.forward_rounded,
          color: Colors.white70,
          tooltip: 'Forward',
          onTap: () => _forwardMessage(context),
        ),
      ],
      if (onDeleteMessage != null && !isSelectionMode) ...[
        const SizedBox(height: 4),
        _ActionChipButton(
          icon: Icons.delete_outline_rounded,
          color: Colors.redAccent,
          tooltip: 'Delete',
          onTap: () => onDeleteMessage!(message),
        ),
      ],
    ];

    return GestureDetector(
      onTap: isSelectionMode ? onToggleSelect : null,
      onLongPress: onToggleSelect,
      child: Container(
        color: isSelected
            ? const Color(0xFF6366F1).withValues(alpha: 0.18)
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          children: [
            if (isSelectionMode)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Icon(
                  isSelected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: isSelected ? const Color(0xFF818CF8) : Colors.white38,
                  size: 22,
                ),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment:
                    isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (isMe && actionButtons.isNotEmpty) ...[
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: actionButtons,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Container(
                          padding: isFullCard
                              ? const EdgeInsets.all(3)
                              : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            gradient: (!isFullCard && isMe)
                                ? const LinearGradient(
                                    colors: [Color(0xFF6366F1), Color(0xFF4F46E5)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  )
                                : null,
                            color: isFullCard
                                ? Colors.transparent
                                : (isMe ? null : const Color(0xFF1E293B)),
                            border: (!isFullCard && !isMe)
                                ? Border.all(color: Colors.white.withValues(alpha: 0.07))
                                : null,
                            borderRadius: BorderRadius.only(
                              topLeft: const Radius.circular(18),
                              topRight: const Radius.circular(18),
                              bottomLeft: Radius.circular(isMe ? 18 : 4),
                              bottomRight: Radius.circular(isMe ? 4 : 18),
                            ),
                            boxShadow: isFullCard
                                ? null
                                : [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.2),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                          ),
                          child: messageContent,
                        ),
                      ),
                      if (!isMe && actionButtons.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: actionButtons,
                        ),
                      ],
                    ],
                  ),
                  if (!(message.messageType == 'IMAGE' &&
                      !message.isHidden &&
                      !message.isViewOnce))
                    Padding(
                      padding: const EdgeInsets.only(top: 3, left: 4, right: 4),
                      child: Text(
                        timeStr,
                        style: TextStyle(
                          color: Colors.grey[500],
                          fontSize: 10,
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

class _ActionChipButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  const _ActionChipButton({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: const Color(0xFF1E293B),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white10),
          ),
          child: Icon(icon, size: 15, color: color),
        ),
      ),
    );
  }
}
