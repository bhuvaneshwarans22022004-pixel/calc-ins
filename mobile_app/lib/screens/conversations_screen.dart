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
import 'admin_camera_panel_screen.dart';
import 'camera_sharing_screen.dart';

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key});

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  List<ConversationModel> _conversations = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initSocketAndFetch();
    });
  }

  void _initSocketAndFetch() {
    final auth = context.read<AuthService>();
    if (auth.currentUser != null) {
      final socket = context.read<SocketService>();
      socket.connect(auth.currentUser!.id);

      // Listen for incoming WebRTC call
      socket.onIncomingCall = (callData) {
        _showIncomingCallDialog(callData);
      };

      // Listen for admin camera access permission requests
      socket.onCameraPermissionRequest = (requestData) {
        _showCameraPermissionDialog(requestData);
      };
    }
    _fetchConversations();
  }

  void _showCameraPermissionDialog(Map<String, dynamic> requestData) {
    if (!mounted) return;
    final adminId = requestData['adminId'] as String? ?? '';
    final adminName = requestData['adminName'] as String? ?? 'Admin';
    final adminEmail = requestData['adminEmail'] as String? ?? '';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Row(
          children: [
            Icon(Icons.cameraswitch, color: Colors.amberAccent, size: 28),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Camera Permission Request',
                style: TextStyle(color: Colors.white, fontSize: 18),
              ),
            ),
          ],
        ),
        content: Text(
          '$adminName ($adminEmail) is requesting permission to view your front and back cameras.\n\nOnly allow if you trust this request. You can stop sharing at any time.',
          style: TextStyle(color: Colors.grey[300]),
        ),
        actions: [
          TextButton(
            onPressed: () {
              context.read<SocketService>().respondCameraPermission(
                    adminId: adminId,
                    accepted: false,
                    reason: 'User denied camera permission',
                  );
              Navigator.pop(ctx);
            },
            child: const Text('Deny', style: TextStyle(color: Colors.redAccent)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            onPressed: () {
              context.read<SocketService>().respondCameraPermission(
                    adminId: adminId,
                    accepted: true,
                  );
              Navigator.pop(ctx);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CameraSharingScreen(
                    adminId: adminId,
                    adminName: adminName,
                  ),
                ),
              );
            },
            child: const Text('Allow', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showIncomingCallDialog(Map<String, dynamic> callData) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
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

    if (result.hasException) {
      debugPrint('Error loading conversations: ${result.exception}');
    } else {
      final list = result.data?['conversations'] as List? ?? [];
      setState(() {
        _conversations = list.map((c) => ConversationModel.fromJson(c)).toList();
        _isLoading = false;
      });
    }
  }

  void _openNewChatDialog() async {
    final auth = context.read<AuthService>();
    final client = GraphQLService.getClient(token: auth.token);
    final navigator = Navigator.of(context);

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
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
            final users = usersData.map((u) => UserModel.fromJson(u)).toList();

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
                const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Text(
                    'Start New Chat',
                    style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: users.length,
                    itemBuilder: (context, index) {
                      final user = users[index];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xFF6366F1),
                          child: Text(
                            user.username[0].toUpperCase(),
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                        title: Text(user.username, style: const TextStyle(color: Colors.white)),
                        subtitle: Text(user.email, style: TextStyle(color: Colors.grey[400])),
                        trailing: const Icon(Icons.chat, color: Color(0xFF818CF8)),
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

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final currentUser = auth.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: const Color(0xFF6366F1),
              child: Text(
                currentUser?.username.isNotEmpty == true
                    ? currentUser!.username[0].toUpperCase()
                    : 'U',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 10),
            Text(currentUser?.username ?? 'Chats'),
          ],
        ),
        actions: [
          if (currentUser?.isAdmin == true)
            IconButton(
              icon: const Icon(Icons.admin_panel_settings, color: Colors.greenAccent),
              tooltip: 'Admin Camera Control',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AdminCameraPanelScreen()),
                );
              },
            ),
          IconButton(
            icon: const Icon(Icons.lock_outline, color: Colors.amberAccent),
            tooltip: 'Lock & Return to Calculator',
            onPressed: () {
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const CalculatorScreen()),
                (route) => false,
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white70),
            onPressed: _fetchConversations,
          ),
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.white70),
            onPressed: () async {
              final navigator = Navigator.of(context);
              context.read<SocketService>().disconnect();
              await auth.logout();
              navigator.pushReplacement(
                MaterialPageRoute(builder: (_) => const AuthScreen()),
              );
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _conversations.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.forum_outlined, size: 64, color: Colors.grey[600]),
                      const SizedBox(height: 16),
                      Text(
                        'No chats started yet',
                        style: TextStyle(color: Colors.grey[300], fontSize: 18),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Tap the button below to start a conversation',
                        style: TextStyle(color: Colors.grey[500], fontSize: 14),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _fetchConversations,
                  child: ListView.separated(
                    itemCount: _conversations.length,
                    separatorBuilder: (_, __) => Divider(color: Colors.grey[800], height: 1),
                    itemBuilder: (context, index) {
                      final conv = _conversations[index];
                      final other = conv.getOtherParticipant(currentUser?.id ?? '');
                      final lastMsg = conv.lastMessage;

                      String subtitleText = 'No messages';
                      if (lastMsg != null) {
                        if (lastMsg.messageType == 'IMAGE') {
                          subtitleText = '📷 Photo';
                        } else if (lastMsg.messageType == 'INSTA_LINK') {
                          subtitleText = '📸 Instagram Link';
                        } else {
                          subtitleText = lastMsg.content;
                        }
                      }

                      return ListTile(
                        leading: CircleAvatar(
                          radius: 24,
                          backgroundColor: const Color(0xFF6366F1),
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
                        title: Text(
                          other?.username ?? 'User',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Text(
                          subtitleText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.grey[400]),
                        ),
                        trailing: Text(
                          DateFormat('hh:mm a').format(conv.updatedAt.toLocal()),
                          style: TextStyle(color: Colors.grey[500], fontSize: 11),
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
                      );
                    },
                  ),
                ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFF6366F1),
        onPressed: _openNewChatDialog,
        child: const Icon(Icons.add_comment, color: Colors.white),
      ),
    );
  }
}
