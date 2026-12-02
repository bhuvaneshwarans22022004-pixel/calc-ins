import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:socket_io_client/socket_io_client.dart' as socket_io;
import '../models/message_model.dart';

typedef IncomingCallCallback = void Function(Map<String, dynamic> callData);
typedef CallAcceptedCallback = void Function(Map<String, dynamic> data);
typedef IceCandidateCallback = void Function(Map<String, dynamic> candidateData);
typedef CallEndedCallback = void Function();
typedef MessageReceivedCallback = void Function(MessageModel message);

class SocketService extends ChangeNotifier {
  socket_io.Socket? _socket;
  bool _isConnected = false;

  bool get isConnected => _isConnected;
  socket_io.Socket? get socket => _socket;

  // Callbacks
  IncomingCallCallback? onIncomingCall;
  CallAcceptedCallback? onCallAccepted;
  IceCandidateCallback? onIceCandidate;
  CallEndedCallback? onCallEnded;
  MessageReceivedCallback? onMessageReceived;

  void connect(String userId) {
    if (_socket != null && _socket!.connected) return;

    final socketUrl = dotenv.get('SOCKET_URL', fallback: 'http://10.0.2.2:5000');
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

  void disconnect() {
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
    _isConnected = false;
    notifyListeners();
  }
}
