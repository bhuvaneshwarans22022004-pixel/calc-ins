import 'package:flutter/material.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/conversation_model.dart';
import '../services/auth_service.dart';
import '../services/graphql_service.dart';
import 'admin_chat_viewer_screen.dart';

class AdminChatsListScreen extends StatefulWidget {
  const AdminChatsListScreen({super.key});

  @override
  State<AdminChatsListScreen> createState() => _AdminChatsListScreenState();
}

class _AdminChatsListScreenState extends State<AdminChatsListScreen> {
  List<ConversationModel> _conversations = [];
  bool _isLoading = true;
  String? _error;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _fetchAllConversations();
  }

  Future<void> _fetchAllConversations() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final auth = context.read<AuthService>();
    final client = GraphQLService.getClient(token: auth.token);

    final result = await client.query(
      QueryOptions(
        document: gql(GraphQLService.adminConversationsQuery),
        fetchPolicy: FetchPolicy.networkOnly,
      ),
    );

    if (!mounted) return;
    if (result.hasException) {
      setState(() {
        _isLoading = false;
        _error = result.exception?.graphqlErrors.isNotEmpty == true
            ? result.exception!.graphqlErrors.first.message
            : 'Failed to load user chats';
      });
    } else {
      final list = result.data?['adminConversations'] as List? ?? [];
      setState(() {
        _conversations = list.map((c) => ConversationModel.fromJson(c)).toList();
        _isLoading = false;
      });
    }
  }

  String _previewLabel(ConversationModel conv) {
    final msg = conv.lastMessage;
    if (msg == null) return 'No messages yet';
    final prefix = msg.sender.username.isNotEmpty ? '${msg.sender.username}: ' : '';
    if (msg.isDeleted) return '$prefix🗑️ Deleted ${msg.messageType.toLowerCase()}';
    if (msg.isHidden) return '$prefix🙈 Hidden ${msg.messageType.toLowerCase()}';
    if (msg.isViewOnce) return '$prefix' '1️⃣ View Once ${msg.messageType.toLowerCase()}';
    if (msg.messageType == 'IMAGE') return '$prefix📷 Photo';
    if (msg.messageType == 'VIDEO') return '$prefix🎬 Video';
    if (msg.messageType == 'INSTA_LINK') return '$prefix📸 Instagram Link';
    return '$prefix${msg.content}';
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _conversations.where((conv) {
      if (_search.trim().isEmpty) return true;
      final q = _search.toLowerCase();
      final names = conv.participants.map((p) => '${p.username} ${p.email}'.toLowerCase()).join(' ');
      return names.contains(q) || _previewLabel(conv).toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFF080D1A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF111827),
        title: const Text('All User Chats & Media'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _fetchAllConversations,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: const Color(0xFF111827),
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
            child: TextField(
              style: const TextStyle(color: Colors.white, fontSize: 14),
              onChanged: (v) => setState(() => _search = v),
              decoration: InputDecoration(
                hintText: 'Search by user or message...',
                hintStyle: TextStyle(color: Colors.grey[500]),
                prefixIcon: Icon(Icons.search_rounded, color: Colors.grey[400], size: 20),
                filled: true,
                fillColor: const Color(0xFF1E293B),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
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
                    : filtered.isEmpty
                        ? Center(
                            child: Text(
                              'No user conversations found.',
                              style: TextStyle(color: Colors.grey[400]),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _fetchAllConversations,
                            child: ListView.separated(
                              padding: const EdgeInsets.all(12),
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final conv = filtered[index];
                                final pairTitle = conv.participants
                                    .map((p) => p.username)
                                    .join(' ↔ ');
                                final hasHidden = conv.lastMessage?.isHidden == true;

                                return Container(
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF111827),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: hasHidden
                                          ? Colors.redAccent.withValues(alpha: 0.4)
                                          : Colors.white10,
                                    ),
                                  ),
                                  child: ListTile(
                                    leading: const CircleAvatar(
                                      backgroundColor: Color(0xFF6366F1),
                                      child: Icon(Icons.people_alt_rounded, color: Colors.white),
                                    ),
                                    title: Text(
                                      pairTitle.isNotEmpty ? pairTitle : 'Conversation',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                    subtitle: Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        _previewLabel(conv),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: hasHidden ? Colors.redAccent : Colors.grey[400],
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    trailing: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          DateFormat('MMM d, hh:mm a')
                                              .format(conv.updatedAt.toLocal()),
                                          style: TextStyle(
                                            color: Colors.grey[500],
                                            fontSize: 11,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        const Icon(
                                          Icons.chevron_right_rounded,
                                          color: Colors.white30,
                                        ),
                                      ],
                                    ),
                                    onTap: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => AdminChatViewerScreen(
                                            conversation: conv,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
