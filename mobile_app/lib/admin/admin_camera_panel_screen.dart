    import 'package:flutter/material.dart';
    import 'package:graphql_flutter/graphql_flutter.dart';
    import 'package:provider/provider.dart';
    import '../models/user_model.dart';
    import '../services/auth_service.dart';
    import '../services/graphql_service.dart';
    import '../services/socket_service.dart';
    import 'admin_camera_viewer_screen.dart';

    class AdminCameraPanelScreen extends StatefulWidget {
      const AdminCameraPanelScreen({super.key});

      @override
      State<AdminCameraPanelScreen> createState() => _AdminCameraPanelScreenState();
    }

    class _AdminCameraPanelScreenState extends State<AdminCameraPanelScreen> {
      List<UserModel> _users = [];
      bool _isLoading = true;
      UserModel? _pendingTargetUser;
      bool _isWaitingDialogOpen = false;

      @override
      void initState() {
        super.initState();
        _fetchUsers();
        _setupSocketListeners();
      }

      void _setupSocketListeners() {
        final socket = context.read<SocketService>();

        socket.onUserStatusChanged = (data) {
          final userId = data['userId'] as String?;
          final isOnline = data['isOnline'] as bool? ?? false;
          if (userId != null && mounted) {
            setState(() {
              _users = _users.map((u) {
                if (u.id == userId) {
                  return UserModel(
                    id: u.id,
                    username: u.username,
                    email: u.email,
                    role: u.role,
                    avatarUrl: u.avatarUrl,
                    isOnline: isOnline,
                  );
                }
                return u;
              }).toList();
            });
          }
        };

        socket.onCameraPermissionAccepted = (data) {
          final acceptedUserId = data['userId'] as String?;
          if (_pendingTargetUser != null && _pendingTargetUser!.id == acceptedUserId) {
            final target = _pendingTargetUser!;
            _dismissWaitingDialog();
            _pendingTargetUser = null;

            if (mounted) {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AdminCameraViewerScreen(targetUser: target),
                ),
              );
            }
          }
        };

        socket.onCameraPermissionDenied = (data) {
          final reason = (data['reason'] as String?) ?? 'User denied camera permission';
          _dismissWaitingDialog();
          _pendingTargetUser = null;
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(reason),
                backgroundColor: Colors.redAccent,
              ),
            );
          }
        };

        socket.onCameraError = (data) {
          final reason = (data['reason'] as String?) ?? 'Camera request failed';
          _dismissWaitingDialog();
          _pendingTargetUser = null;
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(reason),
                backgroundColor: Colors.orangeAccent,
              ),
            );
          }
        };
      }

      void _dismissWaitingDialog() {
        if (_isWaitingDialogOpen && mounted) {
          _isWaitingDialogOpen = false;
          Navigator.of(context, rootNavigator: true).pop();
        }
      }

      Future<void> _fetchUsers() async {
        setState(() => _isLoading = true);
        final auth = context.read<AuthService>();
        final client = GraphQLService.getClient(token: auth.token);

        final result = await client.query(
          QueryOptions(
            document: gql(GraphQLService.getUsersQuery),
            fetchPolicy: FetchPolicy.networkOnly,
          ),
        );

        if (mounted) {
          if (!result.hasException) {
            final list = result.data?['users'] as List? ?? [];
            setState(() {
              _users = list.map((u) => UserModel.fromJson(u)).toList();
              _isLoading = false;
            });
          } else {
            setState(() => _isLoading = false);
          }
        }
      }

      void _requestUserCamera(UserModel user) {
        final socket = context.read<SocketService>();
        _pendingTargetUser = user;
        socket.requestCameraAccess(user.id);

        _isWaitingDialogOpen = true;
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF1E293B),
            title: const Text('Requesting Permission', style: TextStyle(color: Colors.white)),
            content: Row(
              children: [
                const CircularProgressIndicator(color: Color(0xFF6366F1)),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    'Waiting for ${user.username} to accept camera permission...',
                    style: TextStyle(color: Colors.grey[300]),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  socket.stopCameraSession(targetId: user.id);
                  _pendingTargetUser = null;
                  _isWaitingDialogOpen = false;
                  Navigator.pop(ctx);
                },
                child: const Text('Cancel', style: TextStyle(color: Colors.redAccent)),
              ),
            ],
          ),
        );
      }

      @override
      void dispose() {
        final socket = context.read<SocketService>();
        socket.onUserStatusChanged = null;
        socket.onCameraPermissionAccepted = null;
        socket.onCameraPermissionDenied = null;
        socket.onCameraError = null;
        super.dispose();
      }

      @override
      Widget build(BuildContext context) {
        return Scaffold(
          backgroundColor: const Color(0xFF0F172A),
          appBar: AppBar(
            backgroundColor: const Color(0xFF1E293B),
            title: const Row(
              children: [
                Icon(Icons.admin_panel_settings, color: Colors.amberAccent),
                SizedBox(width: 8),
                Text('Admin Camera Control'),
              ],
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh, color: Colors.white70),
                onPressed: _fetchUsers,
              ),
            ],
          ),
          body: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _users.isEmpty
                  ? const Center(
                      child: Text(
                        'No other users registered yet.',
                        style: TextStyle(color: Colors.white70),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _fetchUsers,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: _users.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final user = _users[index];
                          return Card(
                            color: const Color(0xFF1E293B),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: ListTile(
                              leading: Stack(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: const Color(0xFF6366F1),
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
                                      width: 12,
                                      height: 12,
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
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Text(
                                '${user.email} • ${user.isOnline ? 'Online' : 'Offline'}',
                                style: TextStyle(
                                  color: user.isOnline ? Colors.greenAccent : Colors.grey[400],
                                  fontSize: 12,
                                ),
                              ),
                              trailing: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: user.isOnline
                                      ? const Color(0xFF6366F1)
                                      : const Color(0xFF334155),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onPressed: user.isOnline ? () => _requestUserCamera(user) : null,
                                icon: const Icon(Icons.cameraswitch, size: 18),
                                label: const Text('Request'),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
        );
      }
    }
