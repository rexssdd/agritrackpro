import 'dart:convert';
import 'package:flutter/material.dart';

class PaymentImage extends StatelessWidget {
  const PaymentImage(this.encoded, {super.key, this.height = 260});
  final String encoded;
  final double height;
  @override
  Widget build(BuildContext context) {
    try {
      return Image.memory(base64Decode(encoded),
          height: height,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) =>
              const Text('Image could not be displayed.'));
    } catch (_) {
      return const Text('Image could not be displayed.');
    }
  }
}
