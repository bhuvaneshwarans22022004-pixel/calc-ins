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
        setState(() {
          _messages.add(newMessage);
        });
        _scrollToBottom();
      }
    };
  }

  @override
  void dispose() {
    final socketService = context.read<SocketService>();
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

  Future<void> _sendMessage({String? content, String? mediaUrl, String? messageType}) async {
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
        },
      ),
    );

    if (!result.hasException && result.data != null) {
      final newMsg = MessageModel.fromJson(result.data!['sendMessage']);
      setState(() {
        _messages.add(newMsg);
      });
      _scrollToBottom();
    }
  }

  Future<void> _pickAndSendPhoto() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );

      if (image == null) return;

      setState(() => _isUploadingPhoto = true);

      final uploadedUrl = await UploadService.uploadPhoto(image);

      if (uploadedUrl != null) {
        await _sendMessage(
          mediaUrl: uploadedUrl,
          messageType: 'IMAGE',
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to upload image')),
        );
      }
    } catch (e) {
      debugPrint('Photo pick error: $e');
    } finally {
      if (mounted) {
        setState(() => _isUploadingPhoto = false);
      }
    }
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
                            return MessageBubble(message: msg, isMe: isMe);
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
                    // Send Photo Button
                    IconButton(
                      icon: const Icon(Icons.photo_camera, color: Color(0xFF818CF8)),
                      tooltip: 'Send Photo',
                      onPressed: _isUploadingPhoto ? null : _pickAndSendPhoto,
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
