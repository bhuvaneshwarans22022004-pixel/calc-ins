import 'package:flutter/material.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../models/conversation_model.dart';
import '../models/message_model.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/graphql_service.dart';
import '../services/socket_service.dart';
import '../services/upload_service.dart';
import '../widgets/message_bubble.dart';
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

  @override
  void initState() {
    super.initState();
    _fetchMessages();
    _setupSocket();
  }

  void _setupSocket() {
    final socketService = context.read<SocketService>();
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
  }

  @override
  void dispose() {
    final socketService = context.read<SocketService>();
    socketService.onMessageReceived = null;
    socketService.onMediaUpdated = null;
    socketService.leaveConversation(widget.conversation.id);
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
          duration: const Duration(milliseconds: 300),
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

  Future<void> _uploadAndSendMedia(
    List<XFile> files, {
    required String mediaType,
    bool isViewOnce = false,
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

  Future<void> _captureCameraPhoto({bool isViewOnce = false}) async {
    final image = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
    );
    if (image != null) {
      await _uploadAndSendMedia([image], mediaType: 'IMAGE', isViewOnce: isViewOnce);
    }
  }

  Future<void> _pickGalleryVideo({bool isViewOnce = false}) async {
    final video = await _picker.pickVideo(source: ImageSource.gallery);
    if (video != null) {
      await _uploadAndSendMedia([video], mediaType: 'VIDEO', isViewOnce: isViewOnce);
    }
  }

  Future<void> _recordCameraVideo({bool isViewOnce = false}) async {
    final video = await _picker.pickVideo(source: ImageSource.camera);
    if (video != null) {
      await _uploadAndSendMedia([video], mediaType: 'VIDEO', isViewOnce: isViewOnce);
    }
  }

  Future<void> _showInstaLinkDialog() async {
    final linkController = TextEditingController();
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Share Instagram Reel / Post', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: linkController,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'https://www.instagram.com/reel/...',
            hintStyle: TextStyle(color: Colors.grey[500]),
            filled: true,
            fillColor: const Color(0xFF0F172A),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6366F1)),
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

  void _showAttachmentMenu() {
    bool isViewOnce = false;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                secondary: Icon(
                  Icons.looks_one_rounded,
                  color: isViewOnce ? Colors.amberAccent : Colors.grey[400],
                ),
                title: const Text(
                  'Send as View Once',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Recipient can only view photo/video one time',
                  style: TextStyle(color: Colors.grey[400], fontSize: 12),
                ),
                activeThumbColor: Colors.amberAccent,
                value: isViewOnce,
                onChanged: (val) => setModalState(() => isViewOnce = val),
              ),
              Divider(color: Colors.grey[800], height: 1),
              ListTile(
                leading: const Icon(Icons.photo_library, color: Color(0xFF818CF8)),
                title: const Text('Photos from Gallery', style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickGalleryPhotos(isViewOnce: isViewOnce);
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt, color: Colors.greenAccent),
                title: const Text('Take Photo with Camera', style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  _captureCameraPhoto(isViewOnce: isViewOnce);
                },
              ),
              ListTile(
                leading: const Icon(Icons.video_library, color: Colors.orangeAccent),
                title: const Text('Video from Gallery', style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickGalleryVideo(isViewOnce: isViewOnce);
                },
              ),
              ListTile(
                leading: const Icon(Icons.videocam, color: Colors.redAccent),
                title: const Text('Record Video with Camera', style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  _recordCameraVideo(isViewOnce: isViewOnce);
                },
              ),
              ListTile(
                leading: const Icon(Icons.video_collection_rounded, color: Colors.pinkAccent),
                title: const Text('Share Instagram Reel / Post Link', style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(ctx);
                  _showInstaLinkDialog();
                },
              ),
            ],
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

  @override
  Widget build(BuildContext context) {
    final currentUserId = context.watch<AuthService>().currentUser?.id ?? '';

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        backgroundColor: const Color(0xFF1E293B),
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: const Color(0xFF6366F1),
              child: Text(
                widget.otherUser.username.isNotEmpty
                    ? widget.otherUser.username[0].toUpperCase()
                    : '?',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.otherUser.username,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    widget.otherUser.isOnline ? 'Online' : 'Offline',
                    style: TextStyle(
                      fontSize: 12,
                      color: widget.otherUser.isOnline ? Colors.greenAccent : Colors.grey[400],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          // Video Call Button
          IconButton(
            icon: const Icon(Icons.videocam, color: Color(0xFF818CF8), size: 28),
            tooltip: 'Video Call',
            onPressed: _startVideoCall,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Container(
        color: const Color(0xFF0F172A),
        child: Column(
          children: [
            if (_isUploadingPhoto)
              const LinearProgressIndicator(
                backgroundColor: Color(0xFF1E293B),
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF6366F1)),
              ),

            // Messages List
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _messages.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.chat_bubble_outline, size: 54, color: Colors.grey[600]),
                              const SizedBox(height: 12),
                              Text(
                                'No messages yet.\nSay hello, send photos, or paste an Instagram link!',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.grey[400]),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          itemCount: _messages.length,
                          itemBuilder: (context, index) {
                            final msg = _messages[index];
                            final isMe = msg.sender.id == currentUserId;
                            return MessageBubble(
                              message: msg,
                              isMe: isMe,
                              onHideMedia: _hideMedia,
                              onMarkViewOnceViewed: _markViewOnceViewed,
                            );
                          },
                        ),
            ),

            // Bottom Input Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              color: const Color(0xFF1E293B),
              child: SafeArea(
                child: Row(
                  children: [
                    // Attachment Button (Gallery, Camera, Insta Reel)
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline, color: Color(0xFF818CF8)),
                      tooltip: 'Share Photo or Instagram Reel',
                      onPressed: _isUploadingPhoto ? null : _showAttachmentMenu,
                    ),

                    // Text Input
                    Expanded(
                      child: TextField(
                        controller: _textController,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'Type a message or paste Instagram link...',
                          hintStyle: TextStyle(color: Colors.grey[400], fontSize: 14),
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          filled: true,
                          fillColor: const Color(0xFF0F172A),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Send Button
                    CircleAvatar(
                      backgroundColor: const Color(0xFF6366F1),
                      child: IconButton(
                        icon: const Icon(Icons.send, color: Colors.white, size: 18),
                        onPressed: () {
                          final text = _textController.text.trim();
                          if (text.isNotEmpty) {
                            _textController.clear();
                            _sendMessage(content: text);
                          }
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
