import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class SharedPayload {
  final String type; // 'text', 'images', 'remote_image'
  final String? text;
  final List<String> imagePaths;
  final String? remoteImageUrl;

  SharedPayload({
    required this.type,
    this.text,
    this.imagePaths = const [],
    this.remoteImageUrl,
  });

  factory SharedPayload.fromMap(Map<dynamic, dynamic> map) {
    final type = map['type']?.toString() ?? 'text';
    final rawPaths = map['paths'] as List? ?? [];
    return SharedPayload(
      type: type,
      text: map['text']?.toString(),
      imagePaths: rawPaths.map((e) => e.toString()).toList(),
    );
  }
}

class ShareService extends ChangeNotifier {
  static const MethodChannel _channel = MethodChannel('com.chatcall.app/share');

  SharedPayload? _pendingPayload;
  SharedPayload? get pendingPayload => _pendingPayload;

  void Function(SharedPayload payload)? onShareReceived;

  Future<void> init() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onShared' && call.arguments is Map) {
        final payload = SharedPayload.fromMap(call.arguments as Map);
        _pendingPayload = payload;
        notifyListeners();
        onShareReceived?.call(payload);
      }
    });

    try {
      final initial = await _channel.invokeMethod<dynamic>('getInitialShared');
      if (initial is Map) {
        _pendingPayload = SharedPayload.fromMap(initial);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('ShareService init skipped: $e');
    }
  }

  SharedPayload? consumePendingPayload() {
    final payload = _pendingPayload;
    _pendingPayload = null;
    return payload;
  }

  void clearPendingPayload() {
    _pendingPayload = null;
  }
}
