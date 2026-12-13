import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

/// Uploads product images using a restricted Cloudinary unsigned preset.
class CloudinaryProductImageUploader {
  CloudinaryProductImageUploader({http.Client? client})
      : _client = client ?? http.Client();

  static const cloudName = 'a78gezpf';
  static const uploadPreset = 'agritrackPro';
  static const folder = 'agritrackPro/products';
  final http.Client _client;

  Future<String> upload(XFile file) async {
    final bytes = await file.readAsBytes();
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/image/upload'),
    )
      ..fields['upload_preset'] = uploadPreset
      ..fields['asset_folder'] = folder
      ..files.add(
          http.MultipartFile.fromBytes('file', bytes, filename: file.name));
    final uploaded = await _client.send(request);
    final body = await uploaded.stream.bytesToString();
    if (uploaded.statusCode < 200 || uploaded.statusCode >= 300) {
      throw StateError('Cloudinary upload failed (${uploaded.statusCode}).');
    }
    final result = jsonDecode(body);
    final url = result is Map ? result['secure_url'] : null;
    if (url is! String || url.isEmpty) {
      throw StateError('Cloudinary returned no image URL.');
    }
    return url;
  }
}
