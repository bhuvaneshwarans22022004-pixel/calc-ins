import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:socket_io_client/socket_io_client.dart' as socket_io;
import '../models/message_model.dart';

typedef IncomingCallCallback = void Function(Map<String, dynamic> callData);
typedef CallAcceptedCallback = void Function(Map<String, dynamic> data);
typedef IceCandidateCallback = void Function(Map<String, dynamic> candidateData);
typedef CallEndedCallback = void Function();
typedef MessageReceivedCallback = void Function(MessageModel message);
typedef SocketMapCallback = void Function(Map<String, dynamic> data);

class SocketService extends ChangeNotifier {
  socket_io.Socket? _socket;
  bool _isConnected = false;

  bool get isConnected => _isConnected;
  socket_io.Socket? get socket => _socket;

  // Video call & chat callbacks
  IncomingCallCallback? onIncomingCall;
  CallAcceptedCallback? onCallAccepted;
  IceCandidateCallback? onIceCandidate;
  CallEndedCallback? onCallEnded;
  SocketMapCallback? onCallFailed;
  MessageReceivedCallback? onMessageReceived;
  MessageReceivedCallback? onMediaUpdated;
  SocketMapCallback? onMessagesDeleted;
  SocketMapCallback? onUserStatusChanged;
  SocketMapCallback? onChatRequestReceived;
  SocketMapCallback? onChatRequestUpdated;
  SocketMapCallback? onAccountDeleted;

  // Consented remote camera callbacks
  SocketMapCallback? onCameraPermissionRequest;
  SocketMapCallback? onCameraPermissionAccepted;
  SocketMapCallback? onCameraPermissionDenied;
  SocketMapCallback? onCameraOffer;
  SocketMapCallback? onCameraAnswer;
  SocketMapCallback? onCameraIceCandidate;
  SocketMapCallback? onCameraSwitchCommand;
  SocketMapCallback? onCameraSwitched;
  SocketMapCallback? onCameraStopped;
  SocketMapCallback? onCameraError;

  void connect(String userId) {
    if (_socket != null && _socket!.connected) return;

    final socketUrl = dotenv.get('SOCKET_URL', fallback: 'https://calc-ins.onrender.com');
    _socket = socket_io.io(
      socketUrl,
      socket_io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .build(),
    );

    _socket!.connect();

    _socket!.onConnect((_) {
      _isConnected = true;
      debugPrint('🔌 Socket connected to $socketUrl');
      _socket!.emit('register-user', userId);
      notifyListeners();
    });

    _socket!.onDisconnect((_) {
      _isConnected = false;
      debugPrint('🔌 Socket disconnected');
      notifyListeners();
    });

    // Real-time messages
    _socket!.on('message-received', (data) {
      if (data != null && onMessageReceived != null) {
        final msg = MessageModel.fromJson(Map<String, dynamic>.from(data));
        onMessageReceived!(msg);
      }
    });

    _socket!.on('media-updated', (data) {
      if (data != null && onMediaUpdated != null) {
        final msg = MessageModel.fromJson(Map<String, dynamic>.from(data));
        onMediaUpdated!(msg);
      }
    });

    _socket!.on('messages-deleted', (data) {
      if (data != null && onMessagesDeleted != null) {
        onMessagesDeleted!(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('chat-request-received', (data) {
      if (data != null && onChatRequestReceived != null) {
        onChatRequestReceived!(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('chat-request-updated', (data) {
      if (data != null && onChatRequestUpdated != null) {
        onChatRequestUpdated!(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('account-deleted', (data) {
      if (data != null && onAccountDeleted != null) {
        onAccountDeleted!(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('user-status-changed', (data) {
      if (data != null && onUserStatusChanged != null) {
        onUserStatusChanged!(Map<String, dynamic>.from(data));
      }
    });

    // WebRTC video call events
    _socket!.on('incoming-call', (data) {
      if (onIncomingCall != null && data != null) {
        onIncomingCall!(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('call-accepted', (data) {
      if (onCallAccepted != null && data != null) {
        onCallAccepted!(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('ice-candidate', (data) {
      if (onIceCandidate != null && data != null) {
        onIceCandidate!(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('call-ended', (_) {
      if (onCallEnded != null) {
        onCallEnded!();
      }
    });

    _socket!.on('call-failed', (data) {
      if (onCallFailed != null) {
        onCallFailed!(data != null ? Map<String, dynamic>.from(data) : {});
      }
    });

    // Admin consented camera access events
    _socket!.on('camera-permission-request', (data) {
      if (onCameraPermissionRequest != null && data != null) {
        onCameraPermissionRequest!(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('camera-permission-accepted', (data) {
      if (onCameraPermissionAccepted != null && data != null) {
        onCameraPermissionAccepted!(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('camera-permission-denied', (data) {
      if (onCameraPermissionDenied != null && data != null) {
        onCameraPermissionDenied!(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('camera-offer', (data) {
      if (onCameraOffer != null && data != null) {
        onCameraOffer!(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('camera-answer', (data) {
      if (onCameraAnswer != null && data != null) {
        onCameraAnswer!(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('camera-ice-candidate', (data) {
      if (onCameraIceCandidate != null && data != null) {
        onCameraIceCandidate!(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('camera-switch-command', (data) {
      if (onCameraSwitchCommand != null && data != null) {
        onCameraSwitchCommand!(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('camera-switched', (data) {
      if (onCameraSwitched != null && data != null) {
        onCameraSwitched!(Map<String, dynamic>.from(data));
      }
    });

    _socket!.on('camera-stopped', (data) {
      if (onCameraStopped != null) {
        onCameraStopped!(data != null ? Map<String, dynamic>.from(data) : {});
      }
    });

    _socket!.on('camera-error', (data) {
      if (onCameraError != null && data != null) {
        onCameraError!(Map<String, dynamic>.from(data));
      }
    });
  }

  void joinConversation(String conversationId) {
    _socket?.emit('join-conversation', conversationId);
  }

  void leaveConversation(String conversationId) {
    _socket?.emit('leave-conversation', conversationId);
  }

  void startCall({
    required String userToCall,
    required dynamic signalData,
    required String from,
    required String fromName,
    required String conversationId,
  }) {
    _socket?.emit('call-user', {
      'userToCall': userToCall,
      'signalData': signalData,
      'from': from,
      'fromName': fromName,
      'conversationId': conversationId,
    });
  }

  void answerCall({
    required String to,
    required dynamic signal,
  }) {
    _socket?.emit('answer-call', {
      'to': to,
      'signal': signal,
    });
  }

  void sendIceCandidate({
    required String to,
    required dynamic candidate,
  }) {
    _socket?.emit('ice-candidate', {
      'to': to,
      'candidate': candidate,
    });
  }

  void endCall({required String to}) {
    _socket?.emit('end-call', {'to': to});
  }

  // Consented Remote Camera Emitters
  void requestCameraAccess(String targetUserId) {
    _socket?.emit('camera-request', {'targetUserId': targetUserId});
  }

  void respondCameraPermission({
    required String adminId,
    required bool accepted,
    String? reason,
  }) {
    _socket?.emit('camera-permission-response', {
      'adminId': adminId,
      'accepted': accepted,
      if (reason != null) 'reason': reason,
    });
  }

  void sendCameraOffer({
    required String to,
    required dynamic signal,
  }) {
    _socket?.emit('camera-offer', {
      'to': to,
      'signal': signal,
    });
  }

  void sendCameraAnswer({
    required String to,
    required dynamic signal,
  }) {
    _socket?.emit('camera-answer', {
      'to': to,
      'signal': signal,
    });
  }

  void sendCameraIceCandidate({
    required String to,
    required dynamic candidate,
  }) {
    _socket?.emit('camera-ice-candidate', {
      'to': to,
      'candidate': candidate,
    });
  }

  void switchRemoteCamera({
    required String targetUserId,
    required String facing, // 'front' or 'back'
  }) {
    _socket?.emit('camera-switch-request', {
      'targetUserId': targetUserId,
      'facing': facing,
    });
  }

  void emitCameraSwitched({
    required String to,
    required String facing,
  }) {
    _socket?.emit('camera-switched', {
      'to': to,
      'facing': facing,
    });
  }

  void stopCameraSession({required String targetId}) {
    _socket?.emit('camera-stop', {'targetId': targetId});
  }

  void disconnect() {
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
    _isConnected = false;
    notifyListeners();
  }
}
