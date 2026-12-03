import 'user_model.dart';
import 'message_model.dart';

class ConversationModel {
  final String id;
  final List<UserModel> participants;
  final String? _status; // PENDING, ACCEPTED, REJECTED
  final String? _requestedBy;
  final MessageModel? lastMessage;
  final DateTime updatedAt;

  ConversationModel({
    required this.id,
    required this.participants,
    String status = 'ACCEPTED',
    String requestedBy = '',
    this.lastMessage,
    required this.updatedAt,
  })  : _status = status,
        _requestedBy = requestedBy;

  String get status => _status ?? 'ACCEPTED';
  String get requestedBy => _requestedBy ?? '';

  factory ConversationModel.fromJson(Map<String, dynamic> json) {
    var rawParticipants = json['participants'] as List? ?? [];
    List<UserModel> parsedParticipants = rawParticipants
        .map((p) => UserModel.fromJson(p as Map<String, dynamic>))
        .toList();

    return ConversationModel(
      id: json['id'] ?? json['_id'] ?? '',
      participants: parsedParticipants,
      status: json['status'] ?? 'ACCEPTED',
      requestedBy: json['requestedBy']?.toString() ?? '',
      lastMessage: json['lastMessage'] != null
          ? MessageModel.fromJson(Map<String, dynamic>.from(json['lastMessage']))
          : null,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  UserModel? getOtherParticipant(String currentUserId) {
    for (var p in participants) {
      if (p.id != currentUserId) return p;
    }
    return participants.isNotEmpty ? participants.first : null;
  }
}
