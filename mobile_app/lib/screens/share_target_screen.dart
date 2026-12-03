import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../models/conversation_model.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/graphql_service.dart';
import '../services/share_service.dart';
import '../services/upload_service.dart';

class ShareTargetScreen extends StatefulWidget {
  final SharedPayload payload;

  const ShareTargetScreen({super.key, required this.payload});

  @override
  State<ShareTargetScreen> createState() => _ShareTargetScreenState();
}

class _ShareTargetScreenState extends State<ShareTargetScreen> {
  List<UserModel> _acceptedUsers = [];
  final Set<String> _selectedUserIds = {};
  bool _isLoadingUsers = true;
  bool _isSending = false;
  bool _isViewOnce = false;
  late TextEditingController _captionController;

  bool get _isMediaPayload =>
      widget.payload.type == 'images' ||
      widget.payload.type == 'video' ||
      widget.payload.type == 'remote_image' ||
      widget.payload.type == 'remote_video';

  @override
  void initState() {
    super.initState();
    _captionController = TextEditingController(text: widget.payload.text ?? '');
    _fetchAcceptedUsers();
  }

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _fetchAcceptedUsers() async {
    final auth = context.read<AuthService>();
    final currentUserId = auth.currentUser?.id ?? '';
    final isSelfAdmin = auth.currentUser?.isAdmin == true;
    final client = GraphQLService.getClient(token: auth.token);

    // Only show accepted chat connections (never expose unaccepted users)
    final result = await client.query(
      QueryOptions(
        document: gql(GraphQLService.getConversationsQuery),
        fetchPolicy: FetchPolicy.networkOnly,
      ),
    );

    if (mounted) {
      if (!result.hasException) {
        final list = result.data?['conversations'] as List? ?? [];
        final users = <UserModel>[];
        for (final item in list) {
          final conv = ConversationModel.fromJson(item);
          if (conv.status == 'ACCEPTED') {
            final other = conv.getOtherParticipant(currentUserId);
            if (other != null && (isSelfAdmin || !other.isAdmin)) {
              users.add(other);
            }
          }
        }
        setState(() {
          _acceptedUsers = users;
          _isLoadingUsers = false;
        });
      } else {
        setState(() => _isLoadingUsers = false);
      }
    }
  }

  Future<void> _sendToSelectedUsers() async {
    if (_selectedUserIds.isEmpty) return;

    setState(() => _isSending = true);

    try {
      final auth = context.read<AuthService>();
      final client = GraphQLService.getClient(token: auth.token);

      final List<Map<String, String>> mediaItems = [];

      if (widget.payload.type == 'images' || widget.payload.type == 'video') {
        for (final path in widget.payload.imagePaths) {
          final res = await UploadService.uploadMedia(XFile(path));
          if (res != null && res['url'] != null) {
            mediaItems.add({
              'url': res['url'] as String,
              'mediaType': (res['mediaType'] as String?) ??
                  (widget.payload.type == 'video' ? 'VIDEO' : 'IMAGE'),
            });
          }
        }
        if (mediaItems.isEmpty) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Failed to upload media')),
            );
          }
          return;
        }
      } else if (widget.payload.type == 'remote_image' &&
          widget.payload.remoteImageUrl != null) {
        mediaItems.add({
          'url': widget.payload.remoteImageUrl!,
          'mediaType': 'IMAGE',
        });
      } else if (widget.payload.type == 'remote_video' &&
          widget.payload.remoteImageUrl != null) {
        mediaItems.add({
          'url': widget.payload.remoteImageUrl!,
          'mediaType': 'VIDEO',
        });
      }

      int sentCount = 0;
      for (final targetUserId in _selectedUserIds) {
        final convResult = await client.mutate(
          MutationOptions(
            document: gql(GraphQLService.getOrCreateConversationMutation),
            variables: {'participantId': targetUserId},
          ),
        );

        final conversationId =
            convResult.data?['getOrCreateConversation']?['id'] as String?;
        if (conversationId == null) continue;

        if (mediaItems.isNotEmpty) {
          for (final item in mediaItems) {
            await client.mutate(
              MutationOptions(
                document: gql(GraphQLService.sendMessageMutation),
                variables: {
                  'conversationId': conversationId,
                  'mediaUrl': item['url'],
                  'messageType': item['mediaType'],
                  'isViewOnce': _isViewOnce,
                },
              ),
            );
          }
        } else {
          final text = _captionController.text.trim();
          if (text.isNotEmpty) {
            await client.mutate(
              MutationOptions(
                document: gql(GraphQLService.sendMessageMutation),
                variables: {
                  'conversationId': conversationId,
                  'content': text,
                },
              ),
            );
          }
        }
        sentCount++;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Shared with $sentCount user(s)')),
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Share failed: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  Widget _buildPreview() {
    if (widget.payload.type == 'images' && widget.payload.imagePaths.isNotEmpty) {
      return SizedBox(
        height: 110,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: widget.payload.imagePaths.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, idx) => ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.file(
              File(widget.payload.imagePaths[idx]),
              width: 110,
              height: 110,
              fit: BoxFit.cover,
            ),
          ),
        ),
      );
    }

    if (widget.payload.type == 'video' || widget.payload.type == 'remote_video') {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Row(
          children: [
            Icon(Icons.videocam, color: Colors.orangeAccent, size: 32),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Video ready to send',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
    }

    if (widget.payload.type == 'remote_image' &&
        widget.payload.remoteImageUrl != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: CachedNetworkImage(
          imageUrl: widget.payload.remoteImageUrl!,
          height: 120,
          width: 120,
          fit: BoxFit.cover,
        ),
      );
    }

    return TextField(
      controller: _captionController,
      maxLines: 3,
      style: const TextStyle(color: Colors.white, fontSize: 14),
      decoration: InputDecoration(
        labelText: 'Link / Message to Share',
        labelStyle: TextStyle(color: Colors.grey[400]),
        filled: true,
        fillColor: const Color(0xFF0F172A),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Share to Accepted Chats'),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            color: const Color(0xFF1E293B),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildPreview(),
                if (_isMediaPayload) ...[
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: Icon(
                      Icons.looks_one_rounded,
                      color: _isViewOnce ? Colors.amberAccent : Colors.grey[400],
                    ),
                    title: const Text(
                      'Send as View Once',
                      style: TextStyle(color: Colors.white, fontSize: 14),
                    ),
                    activeThumbColor: Colors.amberAccent,
                    value: _isViewOnce,
                    onChanged: _isSending
                        ? null
                        : (val) => setState(() => _isViewOnce = val),
                  ),
                ],
              ],
            ),
          ),
          if (_isSending)
            const LinearProgressIndicator(
              backgroundColor: Color(0xFF1E293B),
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF6366F1)),
            ),
          Expanded(
            child: _isLoadingUsers
                ? const Center(child: CircularProgressIndicator())
                : _acceptedUsers.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'No accepted chat connections yet.\nSend a chat request using a friend\'s exact User ID first.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white70),
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _acceptedUsers.length,
                        itemBuilder: (context, index) {
                          final user = _acceptedUsers[index];
                          final isSelected = _selectedUserIds.contains(user.id);
                          return CheckboxListTile(
                            value: isSelected,
                            activeColor: const Color(0xFF6366F1),
                            onChanged: _isSending
                                ? null
                                : (checked) {
                                    setState(() {
                                      if (checked == true) {
                                        _selectedUserIds.add(user.id);
                                      } else {
                                        _selectedUserIds.remove(user.id);
                                      }
                                    });
                                  },
                            secondary: CircleAvatar(
                              backgroundColor: const Color(0xFF6366F1),
                              child: Text(
                                user.username.isNotEmpty
                                    ? user.username[0].toUpperCase()
                                    : '?',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                            title: Text(
                              user.username,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '@${user.uniqueId}',
                              style: const TextStyle(color: Color(0xFF818CF8), fontSize: 12),
                            ),
                          );
                        },
                      ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6366F1),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: (_selectedUserIds.isEmpty || _isSending)
                      ? null
                      : _sendToSelectedUsers,
                  icon: const Icon(Icons.send),
                  label: Text(
                    _isSending
                        ? 'Sending...'
                        : 'Send (${_selectedUserIds.length} selected)',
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
