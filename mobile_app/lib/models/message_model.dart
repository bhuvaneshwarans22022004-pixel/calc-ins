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
  final String messageType; // TEXT, IMAGE, VIDEO, INSTA_LINK
  final String content;
  final String mediaUrl;
  final bool isViewOnce;
  final bool isViewed;
  final bool isHidden;
  final UserModel? hiddenBy;
  final bool isDeleted;
  final UserModel? deletedBy;
  final InstaData? instaData;
  final DateTime createdAt;

  MessageModel({
    required this.id,
    required this.sender,
    required this.conversationId,
    required this.messageType,
    required this.content,
    required this.mediaUrl,
    this.isViewOnce = false,
    this.isViewed = false,
    this.isHidden = false,
    this.hiddenBy,
    this.isDeleted = false,
    this.deletedBy,
    this.instaData,
    required this.createdAt,
  });

  MessageModel copyWith({
    bool? isViewed,
    bool? isHidden,
    String? mediaUrl,
    UserModel? hiddenBy,
    bool? isDeleted,
    UserModel? deletedBy,
  }) {
    return MessageModel(
      id: id,
      sender: sender,
      conversationId: conversationId,
      messageType: messageType,
      content: content,
      mediaUrl: mediaUrl ?? this.mediaUrl,
      isViewOnce: isViewOnce,
      isViewed: isViewed ?? this.isViewed,
      isHidden: isHidden ?? this.isHidden,
      hiddenBy: hiddenBy ?? this.hiddenBy,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedBy: deletedBy ?? this.deletedBy,
      instaData: instaData,
      createdAt: createdAt,
    );
  }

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
      isViewOnce: json['isViewOnce'] ?? false,
      isViewed: json['isViewed'] ?? false,
      isHidden: json['isHidden'] ?? false,
      hiddenBy: json['hiddenBy'] is Map<String, dynamic>
          ? UserModel.fromJson(json['hiddenBy'])
          : null,
      isDeleted: json['isDeleted'] ?? false,
      deletedBy: json['deletedBy'] is Map<String, dynamic>
          ? UserModel.fromJson(json['deletedBy'])
          : null,
      instaData: json['instaData'] != null
          ? InstaData.fromJson(Map<String, dynamic>.from(json['instaData']))
          : null,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
