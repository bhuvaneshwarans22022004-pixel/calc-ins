import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

class UploadService {
  static Future<Map<String, dynamic>?> uploadMedia(XFile file) async {
    try {
      final baseUrl = dotenv.get('API_BASE_URL', fallback: 'https://calc-ins.onrender.com');
      final uri = Uri.parse('$baseUrl/api/upload');

      final request = http.MultipartRequest('POST', uri);

      if (kIsWeb) {
        final bytes = await file.readAsBytes();
        request.files.add(
          http.MultipartFile.fromBytes('photo', bytes, filename: file.name),
        );
      } else {
        request.files.add(
          await http.MultipartFile.fromPath('photo', file.path),
        );
      }

      final streamedResponse = await request.send().timeout(const Duration(seconds: 120));
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return data;
      } else {
        debugPrint('Upload failed with status: ${response.statusCode}, body: ${response.body}');
        return null;
      }
    } catch (e) {
      debugPrint('Error uploading media: $e');
      return null;
    }
  }

  static Future<String?> uploadPhoto(XFile file) async {
    final data = await uploadMedia(file);
    return data?['url'] as String?;
  }
}
