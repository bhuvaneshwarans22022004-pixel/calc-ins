import 'user_model.dart';

class InstaData {
  final String url;
  final String title;
  final String author;
  final String thumbnail;

  InstaData({
    this.url = '',
    this.title = '',
    this.author = '',
    this.thumbnail = '',
  });

  factory InstaData.fromJson(Map<String, dynamic>? json) {
    if (json == null) return InstaData();
    return InstaData(
      url: json['url'] ?? '',
      title: json['title'] ?? '',
      author: json['author'] ?? '',
      thumbnail: json['thumbnail'] ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'url': url,
    'title': title,
    'author': author,
    'thumbnail': thumbnail,
  };
}

class MessageModel {
  final String id;
  final UserModel sender;
  final String conversationId;
  final String messageType; // TEXT, IMAGE, INSTA_LINK
  final String content;
  final String mediaUrl;
  final InstaData? instaData;
  final DateTime createdAt;

  MessageModel({
    required this.id,
    required this.sender,
    required this.conversationId,
    required this.messageType,
    required this.content,
    required this.mediaUrl,
    this.instaData,
    required this.createdAt,
  });

  factory MessageModel.fromJson(Map<String, dynamic> json) {
    return MessageModel(
      id: json['id'] ?? json['_id'] ?? '',
      sender: json['sender'] is Map<String, dynamic>
          ? UserModel.fromJson(json['sender'])
          : UserModel(
              id: json['sender']?.toString() ?? '',
              username: '',
              email: '',
              avatarUrl: '',
            ),
      conversationId: json['conversation']?.toString() ?? '',
      messageType: json['messageType'] ?? 'TEXT',
      content: json['content'] ?? '',
      mediaUrl: json['mediaUrl'] ?? '',
      instaData: json['instaData'] != null
          ? InstaData.fromJson(Map<String, dynamic>.from(json['instaData']))
          : null,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

