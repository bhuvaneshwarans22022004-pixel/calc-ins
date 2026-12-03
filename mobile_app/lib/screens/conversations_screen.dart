import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  List<ConversationModel> _chatRequests = [];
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

      socket.onChatRequestReceived = (_) {
        if (mounted) {
          _fetchConversations();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('New chat request received!')),
          );
        }
      };

      socket.onChatRequestUpdated = (data) {
        if (mounted) {
          _fetchConversations();
          final status = data['status'] as String? ?? '';
          if (status == 'ACCEPTED') {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Your chat request was accepted!')),
            );
          }
        }
      };

      socket.onAccountDeleted = (_) {
        if (mounted) {
          _fetchConversations();
        }
      };
    }
    _refreshCurrentUser();
    _fetchConversations();
  }

  Future<void> _refreshCurrentUser() async {
    final auth = context.read<AuthService>();
    if (!auth.isAuthenticated) return;
    final client = GraphQLService.getClient(token: auth.token);
    final res = await client.query(
      QueryOptions(
        document: gql(GraphQLService.meQuery),
        fetchPolicy: FetchPolicy.networkOnly,
      ),
    );
    if (!mounted) return;
    if (!res.hasException && res.data?['me'] != null) {
      final refreshed = UserModel.fromJson(res.data!['me']);
      await auth.updateUser(refreshed);
    }
  }

  Future<void> _logout() async {
    final auth = context.read<AuthService>();
    final socket = context.read<SocketService>();
    final cameraShare = context.read<ConsentedCameraShareService>();
    final navigator = Navigator.of(context);

    await cameraShare.stopSharing();
    if (!mounted) return;
    socket.disconnect();
    await auth.logout();
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AuthScreen()),
      (route) => false,
    );
  }

  Future<void> _confirmAndDeleteAccount() async {
    final auth = context.read<AuthService>();
    final currentUser = auth.currentUser;
    if (currentUser == null) return;

    final socket = context.read<SocketService>();
    final cameraShare = context.read<ConsentedCameraShareService>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final client = GraphQLService.getClient(token: auth.token);

    bool isDeleting = false;
    String? errorMsg;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (modalCtx, setDialogState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF1E293B),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 26),
                SizedBox(width: 8),
                Text('Delete Account', style: TextStyle(color: Colors.white)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Are you sure you want to permanently delete your account (@${currentUser.uniqueId.isNotEmpty ? currentUser.uniqueId : currentUser.username})?',
                  style: TextStyle(color: Colors.grey[200], fontSize: 14),
                ),
                const SizedBox(height: 10),
                Text(
                  'This will permanently remove your profile, unique ID, all conversations, messages, and chat requests. This action cannot be undone.',
                  style: TextStyle(color: Colors.grey[400], fontSize: 12.5),
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    errorMsg!,
                    style: const TextStyle(color: Colors.redAccent, fontSize: 12.5),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: isDeleting ? null : () => Navigator.pop(dialogCtx),
                child: Text('Cancel', style: TextStyle(color: Colors.grey[400])),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                ),
                onPressed: isDeleting
                    ? null
                    : () async {
                        setDialogState(() {
                          isDeleting = true;
                          errorMsg = null;
                        });

                        await cameraShare.stopSharing();
                        final res = await client.mutate(
                          MutationOptions(
                            document: gql(GraphQLService.deleteAccountMutation),
                          ),
                        );

                        if (res.hasException) {
                          final msg = res.exception?.graphqlErrors.isNotEmpty == true
                              ? res.exception!.graphqlErrors.first.message
                              : 'Failed to delete account. Please try again.';
                          if (!modalCtx.mounted) return;
                          setDialogState(() {
                            isDeleting = false;
                            errorMsg = msg;
                          });
                          return;
                        }

                        if (dialogCtx.mounted) {
                          Navigator.pop(dialogCtx);
                        }
                        socket.disconnect();
                        await auth.logout();
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text('Your account has been permanently deleted.'),
                          ),
                        );
                        navigator.pushAndRemoveUntil(
                          MaterialPageRoute(builder: (_) => const AuthScreen()),
                          (route) => false,
                        );
                      },
                child: isDeleting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Delete Permanently'),
              ),
            ],
          );
        },
      ),
    );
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

    final results = await Future.wait([
      client.query(
        QueryOptions(
          document: gql(GraphQLService.getConversationsQuery),
          fetchPolicy: FetchPolicy.networkOnly,
        ),
      ),
      client.query(
        QueryOptions(
          document: gql(GraphQLService.getChatRequestsQuery),
          fetchPolicy: FetchPolicy.networkOnly,
        ),
      ),
    ]);

    if (!mounted) return;

    final convResult = results[0];
    final reqResult = results[1];

    setState(() {
      if (!convResult.hasException) {
        final list = convResult.data?['conversations'] as List? ?? [];
        _conversations = list.map((c) => ConversationModel.fromJson(c)).toList();
      }
      if (!reqResult.hasException) {
        final reqList = reqResult.data?['chatRequests'] as List? ?? [];
        _chatRequests = reqList.map((c) => ConversationModel.fromJson(c)).toList();
      }
      _isLoading = false;
    });
  }

  void _openNewChatDialog() {
    final auth = context.read<AuthService>();
    final client = GraphQLService.getClient(token: auth.token);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final idController = TextEditingController();

    UserModel? foundUser;
    bool isSearching = false;
    bool isSendingRequest = false;
    bool hasSearched = false;
    String? feedbackMsg;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF111827),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setModalState) {
          Future<void> searchExactId() async {
            final query = idController.text.trim().toLowerCase();
            if (query.isEmpty) return;

            setModalState(() {
              isSearching = true;
              hasSearched = true;
              foundUser = null;
              feedbackMsg = null;
            });

            final res = await client.query(
              QueryOptions(
                document: gql(GraphQLService.findUserByUniqueIdQuery),
                variables: {'uniqueId': query},
                fetchPolicy: FetchPolicy.networkOnly,
              ),
            );

            if (!modalCtx.mounted) return;
            setModalState(() {
              isSearching = false;
              if (res.hasException) {
                feedbackMsg = 'Search failed. Please try again.';
              } else if (res.data?['findUserByUniqueId'] != null) {
                foundUser = UserModel.fromJson(res.data!['findUserByUniqueId']);
              } else {
                feedbackMsg = 'No user found with exact ID "$query"';
              }
            });
          }

          Future<void> sendRequest(UserModel target) async {
            setModalState(() {
              isSendingRequest = true;
              feedbackMsg = null;
            });

            final res = await client.mutate(
              MutationOptions(
                document: gql(GraphQLService.sendChatRequestMutation),
                variables: {'uniqueId': target.uniqueId},
              ),
            );

            if (!modalCtx.mounted) return;
            setModalState(() => isSendingRequest = false);

            if (res.hasException) {
              final err = res.exception?.graphqlErrors.isNotEmpty == true
                  ? res.exception!.graphqlErrors.first.message
                  : 'Failed to send request';
              setModalState(() => feedbackMsg = err);
            } else if (res.data?['sendChatRequest'] != null) {
              final conv = ConversationModel.fromJson(res.data!['sendChatRequest']);
              await _fetchConversations();
              if (ctx.mounted) {
                Navigator.pop(ctx);
              }
              if (!mounted) return;
              if (conv.status == 'ACCEPTED') {
                navigator.push(
                  MaterialPageRoute(
                    builder: (_) => ChatScreen(
                      conversation: conv,
                      otherUser: target,
                    ),
                  ),
                ).then((_) => _fetchConversations());
              } else {
                messenger.showSnackBar(
                  SnackBar(
                    content: Text('Chat request sent to ${target.username} (@${target.uniqueId})'),
                  ),
                );
              }
            }
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              MediaQuery.of(modalCtx).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                const SizedBox(height: 16),
                const Text(
                  'Find User by Exact ID',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Enter the full exact User ID (e.g. bhuvi_101) to send a chat request. They must accept before you can chat.',
                  style: TextStyle(color: Colors.grey[400], fontSize: 12),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: idController,
                        style: const TextStyle(color: Colors.white),
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => searchExactId(),
                        decoration: InputDecoration(
                          hintText: 'Enter exact ID (e.g. bhuvi_101)',
                          hintStyle: TextStyle(color: Colors.grey[500], fontSize: 14),
                          prefixIcon: const Icon(
                            Icons.alternate_email,
                            color: Color(0xFF818CF8),
                          ),
                          filled: true,
                          fillColor: const Color(0xFF1E293B),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 50,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF6366F1),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: isSearching ? null : searchExactId,
                        child: isSearching
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('Search'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (feedbackMsg != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      feedbackMsg!,
                      style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                    ),
                  ),
                if (hasSearched && foundUser != null)
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.4)),
                    ),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: const Color(0xFF6366F1),
                        child: Text(
                          foundUser!.username.isNotEmpty
                              ? foundUser!.username[0].toUpperCase()
                              : '?',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
                      title: Text(
                        foundUser!.username,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: Text(
                        '@${foundUser!.uniqueId}',
                        style: const TextStyle(color: Color(0xFF818CF8), fontSize: 12),
                      ),
                      trailing: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF6366F1),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: isSendingRequest ? null : () => sendRequest(foundUser!),
                        child: isSendingRequest
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('Request'),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openRequestsSheet() {
    final auth = context.read<AuthService>();
    final currentUserId = auth.currentUser?.id ?? '';
    final client = GraphQLService.getClient(token: auth.token);

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF111827),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final incoming = _chatRequests
              .where((r) => r.requestedBy != currentUserId)
              .toList();
          final outgoing = _chatRequests
              .where((r) => r.requestedBy == currentUserId)
              .toList();

          Future<void> respond(ConversationModel req, bool accept) async {
            final res = await client.mutate(
              MutationOptions(
                document: gql(GraphQLService.respondChatRequestMutation),
                variables: {'conversationId': req.id, 'accept': accept},
              ),
            );
            if (!res.hasException) {
              await _fetchConversations();
              if (ctx.mounted) {
                setModalState(() {});
                if (_chatRequests.isEmpty) {
                  Navigator.pop(ctx);
                }
              }
            }
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                  const SizedBox(height: 14),
                  const Text(
                    'Chat Requests',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: _chatRequests.isEmpty
                        ? Center(
                            child: Text(
                              'No pending chat requests.',
                              style: TextStyle(color: Colors.grey[400]),
                            ),
                          )
                        : ListView(
                            children: [
                              if (incoming.isNotEmpty) ...[
                                Text(
                                  'Incoming Requests',
                                  style: TextStyle(
                                    color: Colors.grey[400],
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                ...incoming.map((req) {
                                  final other = req.getOtherParticipant(currentUserId);
                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1E293B),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: Colors.white10),
                                    ),
                                    child: ListTile(
                                      leading: CircleAvatar(
                                        backgroundColor: const Color(0xFF6366F1),
                                        child: Text(
                                          other?.username.isNotEmpty == true
                                              ? other!.username[0].toUpperCase()
                                              : '?',
                                          style: const TextStyle(color: Colors.white),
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
                                        '@${other?.uniqueId ?? ''}',
                                        style: const TextStyle(
                                          color: Color(0xFF818CF8),
                                          fontSize: 12,
                                        ),
                                      ),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            icon: const Icon(Icons.close, color: Colors.redAccent),
                                            tooltip: 'Reject',
                                            onPressed: () => respond(req, false),
                                          ),
                                          IconButton(
                                            icon: const Icon(Icons.check_circle, color: Colors.greenAccent),
                                            tooltip: 'Accept',
                                            onPressed: () => respond(req, true),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }),
                                const SizedBox(height: 14),
                              ],
                              if (outgoing.isNotEmpty) ...[
                                Text(
                                  'Sent Requests (Waiting Approval)',
                                  style: TextStyle(
                                    color: Colors.grey[400],
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                ...outgoing.map((req) {
                                  final other = req.getOtherParticipant(currentUserId);
                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1E293B),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: Colors.white10),
                                    ),
                                    child: ListTile(
                                      leading: CircleAvatar(
                                        backgroundColor: Colors.white12,
                                        child: Text(
                                          other?.username.isNotEmpty == true
                                              ? other!.username[0].toUpperCase()
                                              : '?',
                                          style: const TextStyle(color: Colors.white),
                                        ),
                                      ),
                                      title: Text(
                                        other?.username ?? 'User',
                                        style: const TextStyle(color: Colors.white),
                                      ),
                                      subtitle: Text(
                                        '@${other?.uniqueId ?? ''}',
                                        style: TextStyle(color: Colors.grey[400], fontSize: 12),
                                      ),
                                      trailing: const Chip(
                                        label: Text(
                                          'Pending',
                                          style: TextStyle(fontSize: 11, color: Colors.amberAccent),
                                        ),
                                        backgroundColor: Color(0xFF0F172A),
                                      ),
                                    ),
                                  );
                                }),
                              ],
                            ],
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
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
    final currentUserId = currentUser?.id ?? '';
    final socketConnected = context.watch<SocketService>().isConnected;

    final incomingCount =
        _chatRequests.where((r) => r.requestedBy != currentUserId).length;

    final filtered = _conversations.where((conv) {
      final other = conv.getOtherParticipant(currentUserId);
      if (currentUser?.isAdmin != true && other?.isAdmin == true) {
        return false;
      }
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      final name = '${other?.username ?? ''} ${other?.uniqueId ?? ''}'.toLowerCase();
      final preview = _getLastMessagePreview(conv).toLowerCase();
      return name.contains(q) || preview.contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFF080D1A),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFF111827),
        title: GestureDetector(
          onTap: () {
            final uid = currentUser?.uniqueId ?? '';
            if (uid.isNotEmpty) {
              Clipboard.setData(ClipboardData(text: uid));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Copied your ID: $uid')),
              );
            }
          },
          child: Row(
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
                      currentUser?.uniqueId.isNotEmpty == true
                          ? '@${currentUser!.uniqueId}'
                          : (socketConnected ? 'Connected' : 'Connecting...'),
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF818CF8),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          // Chat Requests Button with badge
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.person_add_alt_1_rounded, color: Colors.white70),
                tooltip: 'Chat Requests',
                onPressed: _openRequestsSheet,
              ),
              if (incomingCount > 0)
                Positioned(
                  right: 6,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: Colors.redAccent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$incomingCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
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
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded, color: Colors.white70),
            tooltip: 'Account Menu',
            color: const Color(0xFF1E293B),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            onSelected: (value) {
              if (value == 'copy_id') {
                final uid = currentUser?.uniqueId ?? '';
                if (uid.isNotEmpty) {
                  Clipboard.setData(ClipboardData(text: uid));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Copied your ID: $uid')),
                  );
                }
              } else if (value == 'logout') {
                _logout();
              } else if (value == 'delete_account') {
                _confirmAndDeleteAccount();
              }
            },
            itemBuilder: (_) => [
              if (currentUser?.uniqueId.isNotEmpty == true)
                PopupMenuItem<String>(
                  value: 'copy_id',
                  child: Row(
                    children: [
                      const Icon(Icons.badge_outlined, color: Color(0xFF818CF8), size: 20),
                      const SizedBox(width: 10),
                      Text(
                        'Copy ID (@${currentUser!.uniqueId})',
                        style: const TextStyle(color: Colors.white, fontSize: 13.5),
                      ),
                    ],
                  ),
                ),
              const PopupMenuItem<String>(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout_rounded, color: Colors.white70, size: 20),
                    SizedBox(width: 10),
                    Text('Logout', style: TextStyle(color: Colors.white, fontSize: 13.5)),
                  ],
                ),
              ),
              if (currentUser?.isAdmin != true)
                const PopupMenuItem<String>(
                  value: 'delete_account',
                  child: Row(
                    children: [
                      Icon(Icons.delete_forever_rounded, color: Colors.redAccent, size: 20),
                      SizedBox(width: 10),
                      Text(
                        'Delete Account',
                        style: TextStyle(
                          color: Colors.redAccent,
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: const Color(0xFF111827),
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
            child: TextField(
              controller: _searchController,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: 'Search accepted chats...',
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
                                    : 'No accepted chats yet',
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
                                    : 'Tap New Chat and enter a friend\'s exact User ID (e.g. bhuvi_101) to send a request.',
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
                                  icon: const Icon(Icons.person_search_rounded),
                                  label: const Text('Find by User ID'),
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
                            final other = conv.getOtherParticipant(currentUserId);
                            final preview = _getLastMessagePreview(conv);
                            final isOnline = other?.isOnline == true;

                            return Container(
                              decoration: BoxDecoration(
                                color: const Color(0xFF111827),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.06),
                                ),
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
        icon: const Icon(Icons.person_search_rounded),
        label: const Text('New Chat', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }
}
