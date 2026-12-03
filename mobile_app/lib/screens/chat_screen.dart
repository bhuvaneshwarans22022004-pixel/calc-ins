import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/conversation_model.dart';
import '../models/message_model.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/graphql_service.dart';
import '../services/socket_service.dart';
import '../services/upload_service.dart';
import '../widgets/message_bubble.dart';
import 'private_camera_screen.dart';
import 'video_call_screen.dart';

class ChatScreen extends StatefulWidget {
  final ConversationModel conversation;
  final UserModel otherUser;

  const ChatScreen({
    super.key,
    required this.conversation,
    required this.otherUser,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _picker = ImagePicker();

  List<MessageModel> _messages = [];
  bool _isLoading = true;
  bool _isUploadingPhoto = false;
  bool _showScrollToBottom = false;
  bool _selectionMode = false;
  final Set<String> _selectedIds = {};
  late bool _otherIsOnline;
  SocketService? _socketService;

  @override
  void initState() {
    super.initState();
    _otherIsOnline = widget.otherUser.isOnline;
    _scrollController.addListener(_onScroll);
    _fetchMessages();
    _setupSocket();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    final offset = _scrollController.offset;
    final shouldShow = (max - offset) > 250;
    if (shouldShow != _showScrollToBottom) {
      setState(() => _showScrollToBottom = shouldShow);
    }
  }

  void _setupSocket() {
    final socketService = context.read<SocketService>();
    _socketService = socketService;
    socketService.joinConversation(widget.conversation.id);

    socketService.onMessageReceived = (newMessage) {
      if (newMessage.conversationId == widget.conversation.id) {
        final alreadyExists = _messages.any((m) => m.id == newMessage.id);
        if (!alreadyExists) {
          setState(() {
            _messages.add(newMessage);
          });
          _scrollToBottom();
        }
      }
    };

    socketService.onMediaUpdated = (updatedMessage) {
      if (updatedMessage.conversationId == widget.conversation.id && mounted) {
        setState(() {
          _messages = _messages
              .map((m) => m.id == updatedMessage.id ? updatedMessage : m)
              .toList();
        });
      }
    };

    socketService.onUserStatusChanged = (data) {
      if (data['userId'] == widget.otherUser.id && mounted) {
        setState(() {
          _otherIsOnline = data['isOnline'] == true;
        });
      }
    };

    socketService.onMessagesDeleted = (data) {
      if (data['conversationId'] == widget.conversation.id && mounted) {
        final deleteAll = data['deleteAll'] == true;
        final rawIds = data['messageIds'] as List? ?? [];
        final deletedSet = rawIds.map((e) => e.toString()).toSet();
        setState(() {
          if (deleteAll) {
            _messages.clear();
          } else {
            _messages.removeWhere((m) => deletedSet.contains(m.id));
          }
          _selectedIds.removeAll(deletedSet);
          if (_messages.isEmpty) _selectionMode = false;
        });
      }
    };
  }

  @override
  void dispose() {
    final socketService = _socketService;
    if (socketService != null) {
      socketService.onMessageReceived = null;
      socketService.onMediaUpdated = null;
      socketService.onMessagesDeleted = null;
      socketService.onUserStatusChanged = null;
      socketService.leaveConversation(widget.conversation.id);
    }
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _fetchMessages() async {
    final auth = context.read<AuthService>();
    final client = GraphQLService.getClient(token: auth.token);

    final result = await client.query(
      QueryOptions(
        document: gql(GraphQLService.getMessagesQuery),
        variables: {'conversationId': widget.conversation.id},
        fetchPolicy: FetchPolicy.networkOnly,
      ),
    );

    if (result.hasException) {
      debugPrint('Error fetching messages: ${result.exception}');
      if (mounted) setState(() => _isLoading = false);
    } else {
      final list = result.data?['messages'] as List? ?? [];
      setState(() {
        _messages = list.map((m) => MessageModel.fromJson(m)).toList();
        _isLoading = false;
      });
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage({
    String? content,
    String? mediaUrl,
    String? messageType,
    bool isViewOnce = false,
  }) async {
    final auth = context.read<AuthService>();
    final client = GraphQLService.getClient(token: auth.token);

    final result = await client.mutate(
      MutationOptions(
        document: gql(GraphQLService.sendMessageMutation),
        variables: {
          'conversationId': widget.conversation.id,
          'content': content,
          'mediaUrl': mediaUrl,
          'messageType': messageType ?? 'TEXT',
          'isViewOnce': isViewOnce,
        },
      ),
    );

    if (!result.hasException && result.data != null) {
      final newMsg = MessageModel.fromJson(result.data!['sendMessage']);
      setState(() {
        if (!_messages.any((m) => m.id == newMsg.id)) {
          _messages.add(newMsg);
        }
      });
      _scrollToBottom();
    }
  }

  Future<void> _markViewOnceViewed(MessageModel message) async {
    final auth = context.read<AuthService>();
    final client = GraphQLService.getClient(token: auth.token);

    final result = await client.mutate(
      MutationOptions(
        document: gql(GraphQLService.markMediaViewedMutation),
        variables: {'messageId': message.id},
      ),
    );

    if (!result.hasException && result.data != null && mounted) {
      final updated = MessageModel.fromJson(result.data!['markMediaViewed']);
      setState(() {
        _messages = _messages.map((m) => m.id == updated.id ? updated : m).toList();
      });
    }
  }

  Future<void> _hideMedia(MessageModel message) async {
    final auth = context.read<AuthService>();
    final client = GraphQLService.getClient(token: auth.token);

    final result = await client.mutate(
      MutationOptions(
        document: gql(GraphQLService.hideMediaMutation),
        variables: {'messageId': message.id},
      ),
    );

    if (!result.hasException && result.data != null && mounted) {
      final updated = MessageModel.fromJson(result.data!['hideMedia']);
      setState(() {
        _messages = _messages.map((m) => m.id == updated.id ? updated : m).toList();
      });
    }
  }

  Future<void> _unhideMedia(MessageModel message) async {
    final auth = context.read<AuthService>();
    final client = GraphQLService.getClient(token: auth.token);

    final result = await client.mutate(
      MutationOptions(
        document: gql(GraphQLService.unhideMediaMutation),
        variables: {'messageId': message.id},
      ),
    );

    if (!result.hasException && result.data != null && mounted) {
      final updated = MessageModel.fromJson(result.data!['unhideMedia']);
      setState(() {
        _messages = _messages.map((m) => m.id == updated.id ? updated : m).toList();
      });
    }
  }

  Future<bool> _confirmDelete(String title, String body) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(title, style: const TextStyle(color: Colors.white)),
        content: Text(body, style: TextStyle(color: Colors.grey[300])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _executeDelete({List<String>? messageIds, bool deleteAll = false}) async {
    final auth = context.read<AuthService>();
    final client = GraphQLService.getClient(token: auth.token);

    final result = await client.mutate(
      MutationOptions(
        document: gql(GraphQLService.deleteMessagesMutation),
        variables: {
          'conversationId': widget.conversation.id,
          'messageIds': messageIds,
          'deleteAll': deleteAll,
        },
      ),
    );

    if (!result.hasException && mounted) {
      setState(() {
        if (deleteAll) {
          _messages.clear();
        } else if (messageIds != null) {
          final idSet = messageIds.toSet();
          _messages.removeWhere((m) => idSet.contains(m.id));
        }
        _selectedIds.clear();
        _selectionMode = false;
      });
    }
  }

  Future<void> _deleteSingleMessage(MessageModel message) async {
    final ok = await _confirmDelete(
      'Delete Message?',
      'This will remove it from this chat.',
    );
    if (ok) {
      await _executeDelete(messageIds: [message.id]);
    }
  }

  Future<void> _deleteSelectedMessages() async {
    if (_selectedIds.isEmpty) return;
    final count = _selectedIds.length;
    final ok = await _confirmDelete(
      'Delete $count Message${count == 1 ? '' : 's'}?',
      'Selected messages and media will be removed from this chat.',
    );
    if (ok) {
      await _executeDelete(messageIds: _selectedIds.toList());
    }
  }

  Future<void> _deleteAllMessages() async {
    if (_messages.isEmpty) return;
    final ok = await _confirmDelete(
      'Delete All Messages?',
      'All messages, photos, and videos in this chat will be cleared.',
    );
    if (ok) {
      await _executeDelete(deleteAll: true);
    }
  }

  void _toggleSelection(MessageModel msg) {
    setState(() {
      _selectionMode = true;
      if (_selectedIds.contains(msg.id)) {
        _selectedIds.remove(msg.id);
        if (_selectedIds.isEmpty) _selectionMode = false;
      } else {
        _selectedIds.add(msg.id);
      }
    });
  }

  void _selectAllMessages() {
    setState(() {
      _selectionMode = true;
      if (_selectedIds.length == _messages.length) {
        _selectedIds.clear();
        _selectionMode = false;
      } else {
        _selectedIds
          ..clear()
          ..addAll(_messages.map((m) => m.id));
      }
    });
  }

  Future<void> _uploadAndSendMedia(
    List<XFile> files, {
    required String mediaType,
    bool isViewOnce = false,
    bool deleteLocalAfterUpload = false,
  }) async {
    if (files.isEmpty) return;

    setState(() => _isUploadingPhoto = true);
    int failedCount = 0;

    try {
      for (final file in files) {
        final uploadRes = await UploadService.uploadMedia(file);
        final uploadedUrl = uploadRes?['url'] as String?;
        final resolvedType = (uploadRes?['mediaType'] as String?) ?? mediaType;

        if (uploadedUrl != null) {
          await _sendMessage(
            mediaUrl: uploadedUrl,
            messageType: resolvedType,
            isViewOnce: isViewOnce,
          );
        } else {
          failedCount++;
        }

        if (deleteLocalAfterUpload && !kIsWeb) {
          try {
            final localFile = File(file.path);
            if (localFile.existsSync()) {
              await localFile.delete();
            }
          } catch (_) {}
        }
      }

      if (failedCount > 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to upload $failedCount file(s)')),
        );
      }
    } catch (e) {
      debugPrint('Media upload error: $e');
    } finally {
      if (mounted) {
        setState(() => _isUploadingPhoto = false);
      }
    }
  }

  Future<void> _pickGalleryPhotos({bool isViewOnce = false}) async {
    final images = await _picker.pickMultiImage(imageQuality: 85);
    await _uploadAndSendMedia(images, mediaType: 'IMAGE', isViewOnce: isViewOnce);
  }

  static const MethodChannel _cameraChannel = MethodChannel('com.chatcall.app/share');

  Future<void> _openPrivateCamera({
    required bool videoMode,
    required bool isViewOnce,
  }) async {
    PrivateCaptureResult? result;

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final res = await _cameraChannel.invokeMethod<dynamic>('openPrivateCamera', {
        'videoMode': videoMode,
        'viewOnce': isViewOnce,
      });
      if (res is Map && res['path'] != null) {
        result = PrivateCaptureResult(
          path: res['path'] as String,
          mediaType: (res['mediaType'] as String?) ?? (videoMode ? 'VIDEO' : 'IMAGE'),
          isViewOnce: (res['isViewOnce'] as bool?) ?? isViewOnce,
        );
      }
    } else {
      result = await Navigator.push<PrivateCaptureResult>(
        context,
        MaterialPageRoute(
          builder: (_) => PrivateCameraScreen(
            initialVideoMode: videoMode,
            initialViewOnce: isViewOnce,
          ),
        ),
      );
    }

    if (result != null) {
      await _uploadAndSendMedia(
        [XFile(result.path)],
        mediaType: result.mediaType,
        isViewOnce: result.isViewOnce,
        deleteLocalAfterUpload: true,
      );
    }
  }

  Future<void> _captureCameraPhoto({bool isViewOnce = false}) async {
    await _openPrivateCamera(videoMode: false, isViewOnce: isViewOnce);
  }

  Future<void> _pickGalleryVideo({bool isViewOnce = false}) async {
    final video = await _picker.pickVideo(source: ImageSource.gallery);
    if (video != null) {
      await _uploadAndSendMedia([video], mediaType: 'VIDEO', isViewOnce: isViewOnce);
    }
  }

  Future<void> _recordCameraVideo({bool isViewOnce = false}) async {
    await _openPrivateCamera(videoMode: true, isViewOnce: isViewOnce);
  }

  Future<void> _showInstaLinkDialog() async {
    final linkController = TextEditingController();
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.video_collection_rounded, color: Colors.pinkAccent),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Share Instagram Reel / Post',
                style: TextStyle(color: Colors.white, fontSize: 17),
              ),
            ),
          ],
        ),
        content: TextField(
          controller: linkController,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'https://www.instagram.com/reel/...',
            hintStyle: TextStyle(color: Colors.grey[500]),
            filled: true,
            fillColor: const Color(0xFF0F172A),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(ctx, linkController.text.trim()),
            child: const Text('Send', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    linkController.dispose();

    if (submitted != null && submitted.isNotEmpty) {
      await _sendMessage(content: submitted);
    }
  }

  Widget _buildAttachmentGridTile({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              shape: BoxShape.circle,
              border: Border.all(color: color.withValues(alpha: 0.4)),
            ),
            child: Icon(icon, color: color, size: 26),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }

  void _showAttachmentMenu() {
    bool isViewOnce = false;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF111827),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(
                    color: isViewOnce
                        ? Colors.amberAccent.withValues(alpha: 0.12)
                        : const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isViewOnce
                          ? Colors.amberAccent.withValues(alpha: 0.5)
                          : Colors.white10,
                    ),
                  ),
                  child: SwitchListTile(
                    secondary: Icon(
                      Icons.looks_one_rounded,
                      color: isViewOnce ? Colors.amberAccent : Colors.grey[400],
                    ),
                    title: const Text(
                      'Send as View Once',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      'Photo or video disappears after being opened',
                      style: TextStyle(color: Colors.grey[400], fontSize: 11),
                    ),
                    activeThumbColor: Colors.amberAccent,
                    value: isViewOnce,
                    onChanged: (val) => setModalState(() => isViewOnce = val),
                  ),
                ),
                const SizedBox(height: 18),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.05,
                  children: [
                    _buildAttachmentGridTile(
                      icon: Icons.photo_library_rounded,
                      label: 'Gallery\nPhotos',
                      color: const Color(0xFF818CF8),
                      onTap: () {
                        Navigator.pop(ctx);
                        _pickGalleryPhotos(isViewOnce: isViewOnce);
                      },
                    ),
                    _buildAttachmentGridTile(
                      icon: Icons.camera_alt_rounded,
                      label: 'Private\nPhoto',
                      color: Colors.greenAccent,
                      onTap: () {
                        Navigator.pop(ctx);
                        _captureCameraPhoto(isViewOnce: isViewOnce);
                      },
                    ),
                    _buildAttachmentGridTile(
                      icon: Icons.videocam_rounded,
                      label: 'Private\nVideo',
                      color: Colors.redAccent,
                      onTap: () {
                        Navigator.pop(ctx);
                        _recordCameraVideo(isViewOnce: isViewOnce);
                      },
                    ),
                    _buildAttachmentGridTile(
                      icon: Icons.video_library_rounded,
                      label: 'Gallery\nVideo',
                      color: Colors.orangeAccent,
                      onTap: () {
                        Navigator.pop(ctx);
                        _pickGalleryVideo(isViewOnce: isViewOnce);
                      },
                    ),
                    _buildAttachmentGridTile(
                      icon: Icons.video_collection_rounded,
                      label: 'Instagram\nReel/Post',
                      color: Colors.pinkAccent,
                      onTap: () {
                        Navigator.pop(ctx);
                        _showInstaLinkDialog();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _startVideoCall() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VideoCallScreen(
          targetUserId: widget.otherUser.id,
          targetUserName: widget.otherUser.username,
          isCaller: true,
          conversationId: widget.conversation.id,
        ),
      ),
    );
  }

  String _formatDateLabel(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(local.year, local.month, local.day);
    if (date == today) return 'Today';
    if (date == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return DateFormat('MMM d, y').format(local);
  }

  bool _isSameDay(DateTime a, DateTime b) {
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = context.watch<AuthService>().currentUser?.id ?? '';

    return Scaffold(
      backgroundColor: const Color(0xFF080D1A),
      appBar: _selectionMode
          ? AppBar(
              backgroundColor: const Color(0xFF1E1B4B),
              leading: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () {
                  setState(() {
                    _selectionMode = false;
                    _selectedIds.clear();
                  });
                },
              ),
              title: Text(
                '${_selectedIds.length} selected',
                style: const TextStyle(color: Colors.white, fontSize: 17),
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.select_all_rounded, color: Colors.white),
                  tooltip: 'Select All',
                  onPressed: _selectAllMessages,
                ),
                IconButton(
                  icon: const Icon(Icons.delete_rounded, color: Colors.redAccent),
                  tooltip: 'Delete Selected',
                  onPressed: _selectedIds.isEmpty ? null : _deleteSelectedMessages,
                ),
              ],
            )
          : AppBar(
              titleSpacing: 0,
              elevation: 0,
              backgroundColor: const Color(0xFF111827),
              title: Row(
                children: [
                  Stack(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                          ),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          widget.otherUser.username.isNotEmpty
                              ? widget.otherUser.username[0].toUpperCase()
                              : '?',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _otherIsOnline ? Colors.greenAccent : Colors.grey,
                            border: Border.all(color: const Color(0xFF111827), width: 2),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.otherUser.username,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          _otherIsOnline ? 'Online' : 'Offline',
                          style: TextStyle(
                            fontSize: 11,
                            color: _otherIsOnline ? Colors.greenAccent : Colors.grey[400],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: InkWell(
                    onTap: _startVideoCall,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: const Color(0xFF818CF8).withValues(alpha: 0.4),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.videocam_rounded, color: Color(0xFF818CF8), size: 20),
                          SizedBox(width: 4),
                          Text(
                            'Call',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, color: Colors.white70),
                  color: const Color(0xFF1E293B),
                  onSelected: (value) {
                    if (value == 'select') {
                      setState(() => _selectionMode = true);
                    } else if (value == 'select_all') {
                      _selectAllMessages();
                    } else if (value == 'delete_all') {
                      _deleteAllMessages();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'select',
                      child: Text('Select Messages', style: TextStyle(color: Colors.white)),
                    ),
                    PopupMenuItem(
                      value: 'select_all',
                      child: Text('Select All Messages', style: TextStyle(color: Colors.white)),
                    ),
                    PopupMenuItem(
                      value: 'delete_all',
                      child: Text(
                        'Delete All Messages',
                        style: TextStyle(color: Colors.redAccent),
                      ),
                    ),
                  ],
                ),
              ],
            ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF080D1A), Color(0xFF0F172A)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Stack(
          children: [
            Column(
              children: [
                if (_isUploadingPhoto)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    color: const Color(0xFF111827),
                    child: const Row(
                      children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 10),
                        Text(
                          'Uploading media...',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),

                // Messages List
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : _messages.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(32),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(20),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF6366F1).withValues(alpha: 0.14),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.chat_bubble_outline_rounded,
                                        size: 46,
                                        color: Color(0xFF818CF8),
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    const Text(
                                      'Say Hello!',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Send private photos, videos, Instagram Reels, or start a live video call.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: Colors.grey[400], fontSize: 13),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.only(top: 10, bottom: 16),
                              itemCount: _messages.length,
                              itemBuilder: (context, index) {
                                final msg = _messages[index];
                                final isMe = msg.sender.id == currentUserId;
                                final showDateChip = index == 0 ||
                                    !_isSameDay(
                                      _messages[index - 1].createdAt,
                                      msg.createdAt,
                                    );

                                return Column(
                                  children: [
                                    if (showDateChip)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 10),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF1E293B),
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(color: Colors.white10),
                                          ),
                                          child: Text(
                                            _formatDateLabel(msg.createdAt),
                                            style: TextStyle(
                                              color: Colors.grey[400],
                                              fontSize: 11,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ),
                                    MessageBubble(
                                      message: msg,
                                      isMe: isMe,
                                      isSelectionMode: _selectionMode,
                                      isSelected: _selectedIds.contains(msg.id),
                                      onToggleSelect: () => _toggleSelection(msg),
                                      onHideMedia: _hideMedia,
                                      onUnhideMedia: _unhideMedia,
                                      onDeleteMessage: _deleteSingleMessage,
                                      onMarkViewOnceViewed: _markViewOnceViewed,
                                    ),
                                  ],
                                );
                              },
                            ),
                ),

                // Floating Compose Bar
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  decoration: const BoxDecoration(
                    color: Color(0xFF0B1120),
                    border: Border(top: BorderSide(color: Colors.white10)),
                  ),
                  child: SafeArea(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.add_rounded, color: Color(0xFF818CF8)),
                                tooltip: 'Attachments & View Once',
                                onPressed: _isUploadingPhoto ? null : _showAttachmentMenu,
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.camera_alt_rounded,
                                  color: Colors.white70,
                                  size: 20,
                                ),
                                tooltip: 'Private Camera',
                                onPressed: _isUploadingPhoto
                                    ? null
                                    : () => _captureCameraPhoto(isViewOnce: false),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _textController,
                            minLines: 1,
                            maxLines: 4,
                            style: const TextStyle(color: Colors.white, fontSize: 15),
                            decoration: InputDecoration(
                              hintText: 'Message or Insta link...',
                              hintStyle: TextStyle(color: Colors.grey[500], fontSize: 14),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 11,
                              ),
                              filled: true,
                              fillColor: const Color(0xFF1E293B),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: const BorderSide(color: Colors.white10),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: const BorderSide(color: Colors.white10),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: const BorderSide(color: Color(0xFF6366F1)),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () {
                            final text = _textController.text.trim();
                            if (text.isNotEmpty) {
                              _textController.clear();
                              _sendMessage(content: text);
                            }
                          },
                          child: Container(
                            width: 46,
                            height: 46,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                              ),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            if (_showScrollToBottom)
              Positioned(
                right: 16,
                bottom: 84,
                child: FloatingActionButton.small(
                  backgroundColor: const Color(0xFF1E293B),
                  foregroundColor: Colors.white,
                  onPressed: _scrollToBottom,
                  child: const Icon(Icons.keyboard_arrow_down_rounded),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
