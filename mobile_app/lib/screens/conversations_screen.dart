import 'package:flutter/material.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../models/conversation_model.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/graphql_service.dart';
import '../services/socket_service.dart';
import 'auth_screen.dart';
import 'chat_screen.dart';
import 'calculator_screen.dart';
import 'video_call_screen.dart';
import '../admin/admin_dashboard_screen.dart';
import '../admin/admin_camera_permission_handler.dart';
import '../admin/consented_camera_share_service.dart';

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key});

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  List<ConversationModel> _conversations = [];
  bool _isLoading = true;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initSocketAndFetch();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _initSocketAndFetch() {
    final auth = context.read<AuthService>();
    if (auth.currentUser != null) {
      final socket = context.read<SocketService>();
      socket.connect(auth.currentUser!.id);

      socket.onIncomingCall = (callData) {
        _showIncomingCallDialog(callData);
      };

      socket.onCameraPermissionRequest = (requestData) {
        if (mounted) {
          showAdminCameraPermissionDialog(context, requestData);
        }
      };

      socket.onMessageReceived = (_) {
        if (mounted) _fetchConversations();
      };

      socket.onMediaUpdated = (_) {
        if (mounted) _fetchConversations();
      };
    }
    _fetchConversations();
  }

  void _showIncomingCallDialog(Map<String, dynamic> callData) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.video_call, color: Colors.greenAccent, size: 28),
            SizedBox(width: 8),
            Text('Incoming Video Call', style: TextStyle(color: Colors.white)),
          ],
        ),
        content: Text(
          '${callData['fromName'] ?? 'Someone'} is video calling you...',
          style: TextStyle(color: Colors.grey[300]),
        ),
        actions: [
          TextButton(
            onPressed: () {
              final socket = context.read<SocketService>();
              socket.endCall(to: callData['from']);
              Navigator.pop(ctx);
            },
            child: const Text('Decline', style: TextStyle(color: Colors.redAccent)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => VideoCallScreen(
                    targetUserId: callData['from'],
                    targetUserName: callData['fromName'] ?? 'Caller',
                    isCaller: false,
                    incomingSignal: callData['signal'],
                    conversationId: callData['conversationId'] ?? '',
                  ),
                ),
              );
            },
            child: const Text('Accept', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _fetchConversations() async {
    final auth = context.read<AuthService>();
    final client = GraphQLService.getClient(token: auth.token);

    final result = await client.query(
      QueryOptions(
        document: gql(GraphQLService.getConversationsQuery),
        fetchPolicy: FetchPolicy.networkOnly,
      ),
    );

    if (mounted) {
      if (result.hasException) {
        debugPrint('Error loading conversations: ${result.exception}');
        setState(() => _isLoading = false);
      } else {
        final list = result.data?['conversations'] as List? ?? [];
        setState(() {
          _conversations = list.map((c) => ConversationModel.fromJson(c)).toList();
          _isLoading = false;
        });
      }
    }
  }

  void _openNewChatDialog() async {
    final auth = context.read<AuthService>();
    final client = GraphQLService.getClient(token: auth.token);
    final navigator = Navigator.of(context);

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF111827),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return FutureBuilder<QueryResult>(
          future: client.query(
            QueryOptions(
              document: gql(GraphQLService.getUsersQuery),
              fetchPolicy: FetchPolicy.networkOnly,
            ),
          ),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final usersData = snapshot.data?.data?['users'] as List? ?? [];
            final isSelfAdmin = auth.currentUser?.isAdmin == true;
            final users = usersData
                .map((u) => UserModel.fromJson(u))
                .where((u) => isSelfAdmin || !u.isAdmin)
                .toList();

            if (users.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(32.0),
                child: Text(
                  'No other registered users found yet.',
                  style: TextStyle(color: Colors.white70),
                  textAlign: TextAlign.center,
                ),
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Text(
                    'Start New Chat',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Divider(color: Colors.white10, height: 1),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: users.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final user = users[index];
                      return Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: ListTile(
                          leading: Stack(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                                  ),
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  user.username.isNotEmpty
                                      ? user.username[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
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
                                    color: user.isOnline ? Colors.greenAccent : Colors.grey,
                                    border: Border.all(
                                      color: const Color(0xFF1E293B),
                                      width: 2,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          title: Text(
                            user.username,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            user.email,
                            style: TextStyle(color: Colors.grey[400], fontSize: 12),
                          ),
                          trailing: const Icon(
                            Icons.arrow_forward_ios_rounded,
                            color: Color(0xFF818CF8),
                            size: 16,
                          ),
                          onTap: () async {
                            Navigator.pop(ctx);
                            final convResult = await client.mutate(
                              MutationOptions(
                                document: gql(GraphQLService.getOrCreateConversationMutation),
                                variables: {'participantId': user.id},
                              ),
                            );

                            if (convResult.data != null) {
                              final conv = ConversationModel.fromJson(
                                convResult.data!['getOrCreateConversation'],
                              );
                              navigator.push(
                                MaterialPageRoute(
                                  builder: (_) => ChatScreen(
                                    conversation: conv,
                                    otherUser: user,
                                  ),
                                ),
                              ).then((_) => _fetchConversations());
                            }
                          },
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  String _getLastMessagePreview(ConversationModel conv) {
    final lastMsg = conv.lastMessage;
    if (lastMsg == null) return 'Start a conversation';
    if (lastMsg.isHidden) return '🙈 Media hidden';
    if (lastMsg.isViewOnce) {
      return lastMsg.isViewed
          ? '⏱️ Opened (View Once)'
          : '1️⃣ View Once ${lastMsg.messageType == 'VIDEO' ? 'Video' : 'Photo'}';
    }
    if (lastMsg.messageType == 'IMAGE') return '📷 Photo';
    if (lastMsg.messageType == 'VIDEO') return '🎬 Video';
    if (lastMsg.messageType == 'INSTA_LINK') return '📸 Instagram Link';
    return lastMsg.content;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final currentUser = auth.currentUser;
    final socketConnected = context.watch<SocketService>().isConnected;

    final filtered = _conversations.where((conv) {
      final other = conv.getOtherParticipant(currentUser?.id ?? '');
      if (currentUser?.isAdmin != true && other?.isAdmin == true) {
        return false;
      }
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      final name = (other?.username ?? '').toLowerCase();
      final preview = _getLastMessagePreview(conv).toLowerCase();
      return name.contains(q) || preview.contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFF080D1A),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFF111827),
        title: Row(
          children: [
            Stack(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                    ),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    currentUser?.username.isNotEmpty == true
                        ? currentUser!.username[0].toUpperCase()
                        : 'U',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: socketConnected ? Colors.greenAccent : Colors.orangeAccent,
                      border: Border.all(color: const Color(0xFF111827), width: 1.5),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    currentUser?.username ?? 'Chats',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    socketConnected ? 'Connected' : 'Connecting...',
                    style: TextStyle(
                      fontSize: 11,
                      color: socketConnected ? Colors.greenAccent : Colors.orangeAccent,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (currentUser?.isAdmin == true)
            IconButton(
              icon: const Icon(Icons.admin_panel_settings, color: Colors.greenAccent),
              tooltip: 'Admin Control Panel',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
                );
              },
            ),
          IconButton(
            icon: const Icon(Icons.lock_outline_rounded, color: Colors.amberAccent),
            tooltip: 'Lock & Return to Calculator',
            onPressed: () async {
              final navigator = Navigator.of(context);
              await context.read<ConsentedCameraShareService>().stopSharing();
              navigator.pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const CalculatorScreen()),
                (route) => false,
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
            onPressed: _fetchConversations,
          ),
          IconButton(
            icon: const Icon(Icons.logout_rounded, color: Colors.white70),
            onPressed: () async {
              final navigator = Navigator.of(context);
              await context.read<ConsentedCameraShareService>().stopSharing();
              if (!context.mounted) return;
              context.read<SocketService>().disconnect();
              await auth.logout();
              navigator.pushReplacement(
                MaterialPageRoute(builder: (_) => const AuthScreen()),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Search Bar
          Container(
            color: const Color(0xFF111827),
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
            child: TextField(
              controller: _searchController,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: 'Search chats...',
                hintStyle: TextStyle(color: Colors.grey[500], fontSize: 14),
                prefixIcon: Icon(Icons.search_rounded, color: Colors.grey[400], size: 20),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close, size: 18, color: Colors.white54),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                filled: true,
                fillColor: const Color(0xFF1E293B),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(22),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF6366F1).withValues(alpha: 0.14),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.forum_outlined,
                                  size: 52,
                                  color: Color(0xFF818CF8),
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                _searchQuery.isNotEmpty
                                    ? 'No matching chats'
                                    : 'No chats started yet',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _searchQuery.isNotEmpty
                                    ? 'Try a different search term'
                                    : 'Tap New Chat to message, call, or share private photos & videos',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.grey[400], fontSize: 13),
                              ),
                              if (_searchQuery.isEmpty) ...[
                                const SizedBox(height: 20),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF6366F1),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 12,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  onPressed: _openNewChatDialog,
                                  icon: const Icon(Icons.add_comment_rounded),
                                  label: const Text('Start New Chat'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _fetchConversations,
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final conv = filtered[index];
                            final other = conv.getOtherParticipant(currentUser?.id ?? '');
                            final preview = _getLastMessagePreview(conv);
                            final isOnline = other?.isOnline == true;

                            return Container(
                              decoration: BoxDecoration(
                                color: const Color(0xFF111827),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
                              ),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 6,
                                ),
                                leading: Stack(
                                  children: [
                                    Container(
                                      width: 48,
                                      height: 48,
                                      decoration: const BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                                        ),
                                        shape: BoxShape.circle,
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        other?.username.isNotEmpty == true
                                            ? other!.username[0].toUpperCase()
                                            : '?',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 18,
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      right: 0,
                                      bottom: 0,
                                      child: Container(
                                        width: 13,
                                        height: 13,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: isOnline ? Colors.greenAccent : Colors.grey,
                                          border: Border.all(
                                            color: const Color(0xFF111827),
                                            width: 2,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                title: Text(
                                  other?.username ?? 'User',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                    preview,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: Colors.grey[400], fontSize: 13),
                                  ),
                                ),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      DateFormat('hh:mm a').format(conv.updatedAt.toLocal()),
                                      style: TextStyle(color: Colors.grey[500], fontSize: 11),
                                    ),
                                    const SizedBox(height: 6),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      color: Colors.white24,
                                      size: 18,
                                    ),
                                  ],
                                ),
                                onTap: () {
                                  if (other != null) {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ChatScreen(
                                          conversation: conv,
                                          otherUser: other,
                                        ),
                                      ),
                                    ).then((_) => _fetchConversations());
                                  }
                                },
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF6366F1),
        foregroundColor: Colors.white,
        onPressed: _openNewChatDialog,
        icon: const Icon(Icons.add_comment_rounded),
        label: const Text('New Chat', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }
}
