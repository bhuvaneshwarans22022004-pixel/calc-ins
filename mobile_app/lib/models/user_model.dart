class UserModel {
  final String id;
  final String username;
  final String? _uniqueId;
  final String email;
  final String role;
  final String avatarUrl;
  final bool isOnline;

  UserModel({
    required this.id,
    required this.username,
    String uniqueId = '',
    required this.email,
    this.role = 'USER',
    required this.avatarUrl,
    this.isOnline = false,
  }) : _uniqueId = uniqueId;

  String get uniqueId => _uniqueId ?? '';
  bool get isAdmin => role.toUpperCase() == 'ADMIN';

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      uniqueId: (json['uniqueId'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      role: (json['role'] ?? 'USER').toString(),
      avatarUrl: (json['avatarUrl'] ?? '').toString(),
      isOnline: json['isOnline'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'uniqueId': uniqueId,
    'email': email,
    'role': role,
    'avatarUrl': avatarUrl,
    'isOnline': isOnline,
  };
}
