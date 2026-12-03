import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/socket_service.dart';
import 'consented_camera_share_service.dart';

void showAdminCameraPermissionDialog(
  BuildContext context,
  Map<String, dynamic> requestData,
) {
  final adminId = requestData['adminId'] as String? ?? '';
  final adminName = requestData['adminName'] as String? ?? 'Admin';
  final adminEmail = requestData['adminEmail'] as String? ?? '';

  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF1E293B),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Row(
        children: [
          Icon(Icons.cameraswitch, color: Colors.amberAccent, size: 28),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Camera Permission Request',
              style: TextStyle(color: Colors.white, fontSize: 18),
            ),
          ),
        ],
      ),
      content: Text(
        '$adminName ($adminEmail) is requesting permission to view your front and back cameras.\n\nOnly allow if you trust this request. A compact status bar will remain visible so you can stop sharing anytime.',
        style: TextStyle(color: Colors.grey[300]),
      ),
      actions: [
        TextButton(
          onPressed: () {
            context.read<SocketService>().respondCameraPermission(
                  adminId: adminId,
                  accepted: false,
                  reason: 'User denied camera permission',
                );
            Navigator.pop(ctx);
          },
          child: const Text('Deny', style: TextStyle(color: Colors.redAccent)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
          onPressed: () {
            final socketService = context.read<SocketService>();
            final shareService = context.read<ConsentedCameraShareService>();
            socketService.respondCameraPermission(
              adminId: adminId,
              accepted: true,
            );
            Navigator.pop(ctx);
            shareService.startSharing(
              socketService: socketService,
              adminId: adminId,
              adminName: adminName,
            );
          },
          child: const Text('Allow', style: TextStyle(color: Colors.white)),
        ),
      ],
    ),
  );
}
