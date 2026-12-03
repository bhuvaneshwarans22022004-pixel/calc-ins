import 'package:flutter/material.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:provider/provider.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/graphql_service.dart';
import '../services/share_service.dart';
import 'conversations_screen.dart';
import 'share_target_screen.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool isLogin = true;
  final _formKey = GlobalKey<FormState>();

  final _usernameController = TextEditingController();
  final _uniqueIdController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    // Wake up the backend (e.g. Render cold start) while user types credentials
    GraphQLService.warmUpServer();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _uniqueIdController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final client = GraphQLService.getClient();
      QueryResult result;

      if (isLogin) {
        result = await client.mutate(
          MutationOptions(
            document: gql(GraphQLService.loginMutation),
            variables: {
              'email': _emailController.text.trim(),
              'password': _passwordController.text,
            },
          ),
        );
      } else {
        result = await client.mutate(
          MutationOptions(
            document: gql(GraphQLService.registerMutation),
            variables: {
              'username': _usernameController.text.trim(),
              'uniqueId': _uniqueIdController.text.trim().toLowerCase(),
              'email': _emailController.text.trim(),
              'password': _passwordController.text,
            },
          ),
        );
      }

      if (result.hasException) {
        final errors = result.exception?.graphqlErrors;
        final linkEx = result.exception?.linkException;
        setState(() {
          if (errors != null && errors.isNotEmpty) {
            _errorMessage = errors.first.message;
          } else if (linkEx != null) {
            _errorMessage =
                'Connection error: ${linkEx.originalException ?? 'Could not reach server. If using Render free tier, wait a few seconds and retry.'}';
          } else {
            _errorMessage = 'Authentication failed. Please check backend connection.';
          }
        });
        return;
      }

      final Map<String, dynamic>? data = isLogin
          ? (result.data?['login'] as Map<String, dynamic>?)
          : (result.data?['register'] as Map<String, dynamic>?);

      if (data != null && mounted) {
        final token = data['token'] as String;
        final user = UserModel.fromJson(data['user'] as Map<String, dynamic>);

        final authService = context.read<AuthService>();
        final shareService = context.read<ShareService>();
        await authService.setAuth(token, user);

        if (mounted) {
          final pendingShare = shareService.consumePendingPayload();
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const ConversationsScreen()),
          );
          if (pendingShare != null) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ShareTargetScreen(payload: pendingShare),
              ),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'An error occurred: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0F172A), Color(0xFF1E1B4B)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Card(
                color: const Color(0xFF1E293B),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                elevation: 8,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // App Icon / Logo
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                          ),
                          child: const Icon(
                            Icons.video_chat_rounded,
                            size: 48,
                            color: Color(0xFF818CF8),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          isLogin ? 'Welcome Back' : 'Create Account',
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          isLogin
                              ? 'Sign in to start chatting & calling'
                              : 'Join to chat, share photos, & video call',
                          style: TextStyle(
                            color: Colors.grey[400],
                            fontSize: 13,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 24),

                        if (_errorMessage != null)
                          Container(
                            padding: const EdgeInsets.all(10),
                            margin: const EdgeInsets.only(bottom: 16),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.error_outline, color: Colors.redAccent, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorMessage!,
                                    style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        if (!isLogin) ...[
                          TextFormField(
                            controller: _usernameController,
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                              labelText: 'Username',
                              labelStyle: TextStyle(color: Colors.grey[400]),
                              prefixIcon: const Icon(Icons.person, color: Color(0xFF818CF8)),
                              filled: true,
                              fillColor: const Color(0xFF0F172A),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            validator: (v) => v == null || v.isEmpty ? 'Enter username' : null,
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _uniqueIdController,
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                              labelText: 'Unique User ID (e.g. bhuvi_101)',
                              hintText: 'bhuvi_101',
                              hintStyle: TextStyle(color: Colors.grey[600]),
                              helperText: 'Friends search this exact ID to send chat requests',
                              helperStyle: TextStyle(color: Colors.grey[400], fontSize: 11),
                              labelStyle: TextStyle(color: Colors.grey[400]),
                              prefixIcon: const Icon(Icons.alternate_email, color: Color(0xFF818CF8)),
                              filled: true,
                              fillColor: const Color(0xFF0F172A),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) {
                                return 'Enter a unique User ID';
                              }
                              if (!RegExp(r'^[a-zA-Z0-9_]{3,24}$').hasMatch(v.trim())) {
                                return 'Use 3-24 letters, numbers, or underscores (_)';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                        ],

                        TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            labelText: 'Email Address',
                            labelStyle: TextStyle(color: Colors.grey[400]),
                            prefixIcon: const Icon(Icons.email, color: Color(0xFF818CF8)),
                            filled: true,
                            fillColor: const Color(0xFF0F172A),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          validator: (v) =>
                              v == null || !v.contains('@') ? 'Enter a valid email' : null,
                        ),
                        const SizedBox(height: 16),

                        TextFormField(
                          controller: _passwordController,
                          obscureText: true,
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            labelText: 'Password',
                            labelStyle: TextStyle(color: Colors.grey[400]),
                            prefixIcon: const Icon(Icons.lock, color: Color(0xFF818CF8)),
                            filled: true,
                            fillColor: const Color(0xFF0F172A),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          validator: (v) =>
                              v == null || v.length < 6 ? 'Password must be at least 6 characters' : null,
                        ),
                        const SizedBox(height: 24),

                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF6366F1),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: _isLoading
                                ? const CircularProgressIndicator(color: Colors.white)
                                : Text(
                                    isLogin ? 'Sign In' : 'Sign Up',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        TextButton(
                          onPressed: () {
                            setState(() {
                              isLogin = !isLogin;
                              _errorMessage = null;
                            });
                          },
                          child: Text(
                            isLogin
                                ? "Don't have an account? Sign Up"
                                : 'Already have an account? Sign In',
                            style: const TextStyle(color: Color(0xFF818CF8)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
