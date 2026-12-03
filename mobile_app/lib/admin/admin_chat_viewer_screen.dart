import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/conversation_model.dart';
import '../models/message_model.dart';
import '../screens/photo_view_screen.dart';
import '../screens/video_player_screen.dart';
import '../services/auth_service.dart';
import '../services/graphql_service.dart';
import '../widgets/insta_preview_card.dart';

class AdminChatViewerScreen extends StatefulWidget {
  final ConversationModel conversation;

  const AdminChatViewerScreen({super.key, required this.conversation});

  @override
  State<AdminChatViewerScreen> createState() => _AdminChatViewerScreenState();
}

class _AdminChatViewerScreenState extends State<AdminChatViewerScreen> {
  List<MessageModel> _messages = [];
  bool _isLoading = true;
  String? _error;
  String _filter = 'ALL'; // ALL, IMAGE, VIDEO, INSTA_LINK, HIDDEN

  @override
  void initState() {
    super.initState();
    _fetchAdminMessages();
  }

  Future<void> _fetchAdminMessages() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final auth = context.read<AuthService>();
    final client = GraphQLService.getClient(token: auth.token);

    final result = await client.query(
      QueryOptions(
        document: gql(GraphQLService.adminMessagesQuery),
        variables: {'conversationId': widget.conversation.id},
        fetchPolicy: FetchPolicy.networkOnly,
      ),
    );

    if (!mounted) return;
    if (result.hasException) {
      setState(() {
        _isLoading = false;
        _error = result.exception?.graphqlErrors.isNotEmpty == true
            ? result.exception!.graphqlErrors.first.message
            : 'Failed to load messages';
      });
    } else {
      final list = result.data?['adminMessages'] as List? ?? [];
      setState(() {
        _messages = list.map((m) => MessageModel.fromJson(m)).toList();
        _isLoading = false;
      });
    }
  }

  List<MessageModel> get _filteredMessages {
    return _messages.where((m) {
      switch (_filter) {
        case 'IMAGE':
          return m.messageType == 'IMAGE';
        case 'VIDEO':
          return m.messageType == 'VIDEO';
        case 'INSTA_LINK':
          return m.messageType == 'INSTA_LINK';
        case 'HIDDEN':
          return msgFilterHidden(m);
        case 'DELETED':
          return m.isDeleted;
        default:
          return true;
      }
    }).toList();
  }

  bool msgFilterHidden(MessageModel m) => m.isHidden || m.isViewOnce;

  Widget _buildFilterChip(String label, String value) {
    final active = _filter == value;
    return ChoiceChip(
      label: Text(label),
      selected: active,
      selectedColor: const Color(0xFF6366F1),
      backgroundColor: const Color(0xFF1E293B),
      labelStyle: TextStyle(
        color: active ? Colors.white : Colors.white70,
        fontSize: 12,
        fontWeight: active ? FontWeight.bold : FontWeight.normal,
      ),
      onSelected: (_) => setState(() => _filter = value),
    );
  }

  Widget _buildAdminMessageCard(MessageModel msg, bool alignRight) {
    final timeStr = DateFormat('MMM d, hh:mm a').format(msg.createdAt.toLocal());

    Widget body;
    if (msg.messageType == 'IMAGE') {
      body = msg.mediaUrl.isNotEmpty
          ? GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PhotoViewScreen(imageUrl: msg.mediaUrl),
                  ),
                );
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: CachedNetworkImage(
                  imageUrl: msg.mediaUrl,
                  width: 240,
                  height: 200,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => Container(
                    width: 240,
                    height: 200,
                    color: const Color(0xFF1E293B),
                    child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
                  errorWidget: (_, __, ___) => Container(
                    width: 240,
                    height: 120,
                    color: const Color(0xFF1E293B),
                    child: const Icon(Icons.broken_image, color: Colors.white54),
                  ),
                ),
              ),
            )
          : const Text(
              'Image URL unavailable',
              style: TextStyle(color: Colors.white54, fontStyle: FontStyle.italic),
            );
    } else if (msg.messageType == 'VIDEO') {
      body = msg.mediaUrl.isNotEmpty
          ? InkWell(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => VideoPlayerScreen(videoUrl: msg.mediaUrl),
                  ),
                );
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 230,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white12),
                ),
                child: const Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: Color(0xFF6366F1),
                      child: Icon(Icons.play_arrow_rounded, color: Colors.white),
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Video • Tap to play',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : const Text(
              'Video URL unavailable',
              style: TextStyle(color: Colors.white54, fontStyle: FontStyle.italic),
            );
    } else if (msg.messageType == 'INSTA_LINK' && msg.instaData != null) {
      body = InstaPreviewCard(instaData: msg.instaData!);
    } else {
      body = Text(
        msg.content,
        style: const TextStyle(color: Colors.white, fontSize: 15),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Column(
        crossAxisAlignment:
            alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                msg.sender.username,
                style: const TextStyle(
                  color: Color(0xFF818CF8),
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (msg.isDeleted) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.orangeAccent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.orangeAccent.withValues(alpha: 0.7)),
                  ),
                  child: Text(
                    'DELETED${msg.deletedBy != null ? ' BY ${msg.deletedBy!.username}' : ''}',
                    style: const TextStyle(
                      color: Colors.orangeAccent,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
              if (msg.isHidden) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.redAccent.withValues(alpha: 0.6)),
                  ),
                  child: Text(
                    'HIDDEN${msg.hiddenBy != null ? ' BY ${msg.hiddenBy!.username}' : ''}',
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
              if (msg.isViewOnce) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.amberAccent.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.6)),
                  ),
                  child: Text(
                    msg.isViewed ? '1x VIEWED' : '1x VIEW ONCE',
                    style: const TextStyle(
                      color: Colors.amberAccent,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: alignRight ? const Color(0xFF1E1B4B) : const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: msg.isDeleted
                    ? Colors.orangeAccent.withValues(alpha: 0.6)
                    : msg.isHidden
                        ? Colors.redAccent.withValues(alpha: 0.5)
                        : Colors.white10,
              ),
            ),
            child: body,
          ),
          const SizedBox(height: 3),
          Text(
            timeStr,
            style: TextStyle(color: Colors.grey[500], fontSize: 10),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final participants = widget.conversation.participants;
    final titleText = participants.map((p) => p.username).join(' ↔ ');
    final firstSenderId = participants.isNotEmpty ? participants.first.id : '';
    final displayed = _filteredMessages;

    return Scaffold(
      backgroundColor: const Color(0xFF080D1A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF111827),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titleText.isNotEmpty ? titleText : 'Conversation Audit',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              '${_messages.length} messages total',
              style: TextStyle(color: Colors.grey[400], fontSize: 11),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _fetchAdminMessages,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: const Color(0xFF111827),
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                _buildFilterChip('All', 'ALL'),
                const SizedBox(width: 8),
                _buildFilterChip('Photos', 'IMAGE'),
                const SizedBox(width: 8),
                _buildFilterChip('Videos', 'VIDEO'),
                const SizedBox(width: 8),
                _buildFilterChip('Insta Links', 'INSTA_LINK'),
                const SizedBox(width: 8),
                _buildFilterChip('Hidden / 1x', 'HIDDEN'),
                const SizedBox(width: 8),
                _buildFilterChip('Deleted', 'DELETED'),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Colors.redAccent),
                        ),
                      )
                    : displayed.isEmpty
                        ? Center(
                            child: Text(
                              'No messages match this filter.',
                              style: TextStyle(color: Colors.grey[400]),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            itemCount: displayed.length,
                            itemBuilder: (context, index) {
                              final msg = displayed[index];
                              final alignRight = msg.sender.id != firstSenderId;
                              return _buildAdminMessageCard(msg, alignRight);
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
