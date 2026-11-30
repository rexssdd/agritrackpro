import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

class PaymentFiles {
  static const channel = MethodChannel('agritrack_pro/files');
  static Future<String?> pickImage({bool qr = false}) async {
    final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: qr ? 900 : 1600,
        maxHeight: qr ? 900 : 2400,
        imageQuality: 88);
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.length > (qr ? 120 : 600) * 1024) {
      throw StateError(
          'Choose a smaller PNG or JPEG (up to ${qr ? 120 : 600} KB).');
    }
    final png = bytes.length > 16 && bytes[0] == 137 && bytes[1] == 80;
    final jpeg = bytes.length > 16 && bytes[0] == 255 && bytes[1] == 216;
    if (!png && !jpeg) throw StateError('Choose a PNG or JPEG image.');
    return base64Encode(bytes);
  }

  static Future<String?> saveQr(String encoded, String orderId) {
    final bytes = base64Decode(encoded);
    final png = bytes.isNotEmpty && bytes[0] == 137;
    return channel.invokeMethod<String>('saveImage', {
      'bytes': bytes,
      'fileName': 'AgriTrack-QR-$orderId.${png ? 'png' : 'jpg'}',
      'mimeType': png ? 'image/png' : 'image/jpeg'
    });
  }

  static Future<String?> savePdf(Uint8List bytes, String name) =>
      channel.invokeMethod<String>('saveFile', {
        'bytes': bytes,
        'fileName': '$name.pdf',
        'mimeType': 'application/pdf'
      });
}
