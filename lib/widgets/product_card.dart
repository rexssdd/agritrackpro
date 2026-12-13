import 'package:flutter/material.dart';
import '../models/entities.dart';
import '../utils/formatters.dart';
import 'product_image_placeholder.dart';

Future<void> showProductDetails(BuildContext context, Product product,
        {VoidCallback? onOrder}) =>
    showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
                title: Text(product.name),
                content: SizedBox(
                    width: 420,
                    child: SingleChildScrollView(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                          ProductPhotoPreview(
                              imageBase64: product.imageBase64,
                              imageUrl: product.imageUrl),
                          const SizedBox(height: 16),
                          Text(product.category),
                          const SizedBox(height: 12),
                          Text('Description',
                              style: Theme.of(context).textTheme.titleSmall),
                          const SizedBox(height: 4),
                          ProductDescription(description: product.description),
                          const SizedBox(height: 8),
                          Text('${peso(product.price)} / ${product.unit}',
                              style: Theme.of(context).textTheme.titleLarge),
                          Text('${product.stock} ${product.unit} available'),
                        ]))),
                actions: [
                  if (onOrder != null)
                    FilledButton(
                        onPressed: () {
                          Navigator.pop(context);
                          onOrder();
                        },
                        child: const Text('Create account and order')),
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close')),
                ]));

/// Shared image-first product display for shopping and every staff workspace.
class ProductGrid extends StatelessWidget {
  const ProductGrid(
      {super.key,
      required this.itemCount,
      required this.itemBuilder,
      this.scrollable = false,
      this.padding = const EdgeInsets.only(bottom: 12)});
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final bool scrollable;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        const gap = 12.0;
        final columns = constraints.maxWidth < 300
            ? 1
            : (constraints.maxWidth / 220).floor().clamp(2, 5);
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        final photoHeight = width.clamp(0, 260).toDouble();
        final textExtra = (MediaQuery.textScalerOf(context).scale(14) - 14)
                .clamp(0, double.infinity) *
            13;
        return GridView.builder(
            primary: false,
            shrinkWrap: !scrollable,
            physics: scrollable ? null : const NeverScrollableScrollPhysics(),
            padding: padding,
            itemCount: itemCount,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisExtent: photoHeight + 264 + textExtra,
                crossAxisSpacing: gap,
                mainAxisSpacing: gap),
            itemBuilder: itemBuilder);
      });
}

class ProductCard extends StatelessWidget {
  const ProductCard(
      {super.key,
      required this.product,
      required this.footer,
      this.menu,
      this.note,
      this.onTap});
  final Product product;
  final Widget footer;
  final Widget? menu;
  final String? note;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final photoSize = constraints.maxWidth.clamp(0, 260).toDouble();
        return Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                onTap: onTap ?? () => showProductDetails(context, product),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Stack(children: [
                        Container(
                            width: double.infinity,
                            height: photoSize,
                            color: Colors.white,
                            child: Center(
                                child: ProductImagePlaceholder(
                                    imageBase64: product.imageBase64,
                                    imageUrl: product.imageUrl,
                                    size: photoSize))),
                        if (product.stock <= product.reorderLevel)
                          Positioned(
                              top: 8,
                              left: 8,
                              child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                      color: product.stock == 0
                                          ? const Color(0xffF1F3F4)
                                          : const Color(0xffFFF3D6),
                                      borderRadius: BorderRadius.circular(8)),
                                  child: Text(
                                      product.stock == 0
                                          ? 'Out of stock'
                                          : 'Low stock',
                                      style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700)))),
                        if (menu != null)
                          Positioned(
                              top: 6,
                              right: 6,
                              child: Material(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(24),
                                  child: menu!)),
                      ]),
                      Expanded(
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Tooltip(
                                        message: product.name,
                                        child: Text(product.name,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14))),
                                    const SizedBox(height: 4),
                                    Text(product.category,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall),
                                    const SizedBox(height: 6),
                                    ProductDescription(
                                        description: product.description,
                                        compact: true),
                                    const SizedBox(height: 8),
                                    FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                            '${peso(product.price)} / ${product.unit}',
                                            style: TextStyle(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .primary,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 18))),
                                    const SizedBox(height: 4),
                                    Text(
                                        '${product.stock} ${product.unit} available',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall),
                                    if (note != null)
                                      Text(note!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall),
                                    const Spacer(),
                                    footer,
                                  ]))),
                    ])));
      });
}

class ProductQuantityControl extends StatelessWidget {
  const ProductQuantityControl(
      {super.key,
      required this.quantity,
      required this.onAdd,
      required this.onRemove});
  final int quantity;
  final VoidCallback? onAdd, onRemove;
  @override
  Widget build(BuildContext context) =>
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        IconButton.outlined(
            tooltip: 'Decrease quantity',
            onPressed: onRemove,
            icon: const Icon(Icons.remove),
            constraints: const BoxConstraints.tightFor(width: 40, height: 40)),
        Expanded(
            child: Text('$quantity',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700))),
        IconButton.filledTonal(
            tooltip: 'Increase quantity',
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            constraints: const BoxConstraints.tightFor(width: 40, height: 40)),
      ]);
}

/// Larger image for order summaries without compressing text into a ListTile.
class ProductSummary extends StatelessWidget {
  const ProductSummary(
      {super.key,
      required this.product,
      required this.subtitle,
      this.controls});
  final Product product;
  final String subtitle;
  final Widget? controls;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.all(12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ProductImagePlaceholder(
            imageBase64: product.imageBase64,
            imageUrl: product.imageUrl,
            size: 96),
        const SizedBox(width: 12),
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              Text(product.name,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              ProductDescription(
                  description: product.description, compact: true),
              const SizedBox(height: 6),
              Text(subtitle),
              if (controls != null) ...[const SizedBox(height: 8), controls!],
            ])),
      ]));
}

class ProductPhotoPreview extends StatelessWidget {
  const ProductPhotoPreview(
      {super.key, required this.imageBase64, this.imageUrl = ''});
  final String imageBase64;
  final String imageUrl;
  @override
  Widget build(BuildContext context) => Center(
      child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: AspectRatio(
              aspectRatio: 1,
              child: ProductImagePlaceholder(
                  imageBase64: imageBase64, imageUrl: imageUrl, size: 300))));
}

/// The same saved description is available in cards, carts, and reports.
class ProductDescription extends StatelessWidget {
  const ProductDescription(
      {super.key, required this.description, this.compact = false});
  final String description;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final text = description.trim().isEmpty
        ? 'No description added yet.'
        : description.trim();
    final content = Text(text,
        maxLines: compact ? 3 : null,
        overflow: compact ? TextOverflow.ellipsis : TextOverflow.clip,
        style: Theme.of(context).textTheme.bodySmall);
    if (!compact || description.trim().isEmpty) return content;
    return Tooltip(
        message: 'Read full description',
        child: Semantics(
            button: true,
            child: InkWell(
                onTap: () => showDialog<void>(
                    context: context,
                    builder: (context) => AlertDialog(
                          title: const Text('Product description'),
                          content: SizedBox(
                              width: 420,
                              child: SingleChildScrollView(
                                  child: SelectableText(text))),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Close'))
                          ],
                        )),
                child: content)));
  }
}
