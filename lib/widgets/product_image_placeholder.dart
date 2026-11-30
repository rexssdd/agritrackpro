import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';

class ProductImagePlaceholder extends StatefulWidget {
  const ProductImagePlaceholder(
      {super.key, this.size = 100, this.imageBase64 = ''});
  final double size;
  final String imageBase64;
  @override
  State<ProductImagePlaceholder> createState() =>
      _ProductImagePlaceholderState();
}

class _ProductImagePlaceholderState extends State<ProductImagePlaceholder> {
  Uint8List? bytes;
  @override
  void initState() {
    super.initState();
    decode();
  }

  @override
  void didUpdateWidget(covariant ProductImagePlaceholder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageBase64 != widget.imageBase64) decode();
  }

  void decode() {
    try {
      bytes =
          widget.imageBase64.isEmpty ? null : base64Decode(widget.imageBase64);
    } on FormatException {
      bytes = null;
    }
  }

  void zoom() => showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
          child: Scaffold(
              appBar: AppBar(title: const Text('Product photo')),
              body: InteractiveViewer(
                  minScale: .5,
                  maxScale: 6,
                  child: Center(
                      child: Image.memory(bytes!,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) =>
                              const Text('Unable to display this photo.')))))));
  @override
  Widget build(BuildContext context) {
    if (bytes != null) {
      return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Material(
              color: Colors.white,
              child: InkWell(
                  onTap: zoom,
                  child: Tooltip(
                      message: 'Tap to enlarge photo',
                      child: Image.memory(bytes!,
                          width: widget.size,
                          height: widget.size,
                          fit: BoxFit.contain,
                          cacheWidth: (widget.size *
                                  MediaQuery.devicePixelRatioOf(context))
                              .round()
                              .clamp(1, 1200),
                          semanticLabel: 'Product photo',
                          gaplessPlayback: true,
                          errorBuilder: (_, __, ___) =>
                              placeholder(context))))));
    }
    return placeholder(context);
  }

  Widget placeholder(BuildContext context) => Semantics(
        label: 'Product image placeholder',
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
            border:
                Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          ),
          child: Icon(Icons.image_outlined,
              size: widget.size * .35,
              color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );
}
