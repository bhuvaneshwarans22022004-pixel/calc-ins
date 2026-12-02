class UserModel {
  final String id;
  final String username;
  final String email;
  final String role;
  final String avatarUrl;
  final bool isOnline;

  UserModel({
    required this.id,
    required this.username,
    required this.email,
    this.role = 'USER',
    required this.avatarUrl,
    this.isOnline = false,
  });

  bool get isAdmin => role.toUpperCase() == 'ADMIN';

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] ?? json['_id'] ?? '',
      username: json['username'] ?? '',
      email: json['email'] ?? '',
      role: json['role'] ?? 'USER',
      avatarUrl: json['avatarUrl'] ?? '',
      isOnline: json['isOnline'] ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'email': email,
    'role': role,
    'avatarUrl': avatarUrl,
    'isOnline': isOnline,
  };
}
