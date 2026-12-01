import 'package:flutter/material.dart';
import '../../models/entities.dart';
import '../../services/store_repository.dart';
import '../../services/cloudinary_product_image_uploader.dart';
import '../../widgets/feedback.dart';
import '../../widgets/product_form_dialog.dart';
import '../../widgets/product_card.dart';
import '../../widgets/agri_ui.dart';
import '../../widgets/agri_page.dart';

class InventoryView extends StatefulWidget {
  final StoreRepository repo;
  final bool isOwner;
  final bool canEditProducts;
  final bool canAdjustStock;
  const InventoryView(
      {super.key,
      required this.repo,
      required this.isOwner,
      this.canEditProducts = false,
      this.canAdjustStock = true});
  @override
  State<InventoryView> createState() => _InventoryViewState();
}

class _InventoryViewState extends State<InventoryView> {
  late final _products = widget.repo.watchProducts();
  String search = '';
  String stockFilter = 'All';
  Future<void> edit(Product? old) async {
    await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ProductFormDialog(
            repo: widget.repo,
            product: old,
            canEditCost: widget.isOwner,
            uploadImage: CloudinaryProductImageUploader().upload));
  }

  Future<void> archive(Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Archive product?'),
        content: Text(
            '${product.name} will no longer appear in the shop or sales checkout.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Archive')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.repo.saveProduct(Product(
        id: product.id,
        name: product.name,
        category: product.category,
        unit: product.unit,
        price: product.price,
        cost: product.cost,
        stock: product.stock,
        reorderLevel: product.reorderLevel,
        description: product.description,
        imageBase64: product.imageBase64,
        active: false,
      ));
    } catch (error) {
      if (mounted) errorMessage(context, error);
    }
  }

  Future<void> adjust(Product p) async {
    final amount = TextEditingController(), reason = TextEditingController();
    bool add = true;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, set) => AlertDialog(
                    title: Text('Adjust ${p.name}'),
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      SegementChoice(
                          add: add, onChanged: (v) => set(() => add = v)),
                      const SizedBox(height: 12),
                      TextField(
                          controller: amount,
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'Quantity')),
                      const SizedBox(height: 12),
                      TextField(
                          controller: reason,
                          decoration: const InputDecoration(
                              labelText: 'Reason / supplier'))
                    ]),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Save'))
                    ])));
    if (ok != true || !mounted) return;
    try {
      final q = int.parse(amount.text);
      if (q <= 0) throw Exception('Quantity must be positive');
      final delta = add ? q : -q;
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text('Preview stock adjustment'),
                content: Text(
                    '${add ? 'Add' : 'Deduct'} $q ${p.unit} for ${p.name}\n\nReason: ${reason.text.trim()}\nStock after change: ${p.stock + delta}'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Back to edit')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Confirm adjustment')),
                ],
              ));
      if (confirmed == true) {
        await widget.repo.adjustStock(p, delta, reason.text);
      }
    } catch (e) {
      if (mounted) errorMessage(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Product>>(
      stream: _products,
      builder: (context, s) {
        if (s.hasError) {
          return const Center(
              child: Text('Unable to load inventory. Please try again.'));
        }
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final products = s.data!
            .where((p) =>
                p.active &&
                (stockFilter == 'All' ||
                    (stockFilter == 'Low stock' &&
                        p.stock > 0 &&
                        p.stock <= p.reorderLevel) ||
                    (stockFilter == 'Out of stock' && p.stock == 0)) &&
                ('${p.name} ${p.category}')
                    .toLowerCase()
                    .contains(search.toLowerCase()))
            .toList();
        return Scaffold(
            body: ListView(padding: const EdgeInsets.all(16), children: [
          AgriPageHeader(
              title: 'Inventory',
              subtitle: 'Products and stock levels',
              icon: Icons.inventory_2_outlined,
              action: widget.isOwner || widget.canEditProducts
                  ? FilledButton.icon(
                      onPressed: () => edit(null),
                      icon: const Icon(Icons.add),
                      label: const Text('Add product'))
                  : null),
          TextField(
              onChanged: (v) => setState(() => search = v),
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search), hintText: 'Search product')),
          const SizedBox(height: 12),
          SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final filter in const [
                  'All',
                  'Low stock',
                  'Out of stock'
                ]) ...[
                  ChoiceChip(
                      label: Text(filter),
                      selected: stockFilter == filter,
                      onSelected: (_) => setState(() => stockFilter = filter)),
                  const SizedBox(width: 8),
                ],
              ])),
          AgriSectionTitle(stockFilter == 'All' ? 'All products' : stockFilter),
          ProductGrid(
              itemCount: products.length,
              itemBuilder: (context, index) {
                final p = products[index];
                return ProductCard(
                    key: ValueKey(p.id),
                    product: p,
                    note: 'Reorder at ${p.reorderLevel} ${p.unit}',
                    footer: OutlinedButton(
                        onPressed: () => showProductDetails(context, p),
                        child: const Text('View product')),
                    menu: widget.isOwner ||
                            widget.canEditProducts ||
                            widget.canAdjustStock
                        ? PopupMenuButton<String>(
                            tooltip: 'Product actions',
                            onSelected: (value) {
                              if (value == 'edit') edit(p);
                              if (value == 'adjust') adjust(p);
                              if (value == 'archive') archive(p);
                            },
                            itemBuilder: (_) => [
                                  if (widget.isOwner || widget.canEditProducts)
                                    const PopupMenuItem(
                                        value: 'edit',
                                        child: Text('Edit product')),
                                  if (widget.canAdjustStock)
                                    const PopupMenuItem(
                                        value: 'adjust',
                                        child: Text('Adjust stock')),
                                  if (widget.isOwner || widget.canEditProducts)
                                    const PopupMenuItem(
                                        value: 'archive',
                                        child: Text('Archive product')),
                                ])
                        : null);
              }),
          if (products.isEmpty)
            const AgriEmptyState(
                title: 'No products found',
                message: 'Try a different search or stock filter.',
                icon: Icons.inventory_2_outlined)
        ]));
      });
}

class SegementChoice extends StatelessWidget {
  final bool add;
  final ValueChanged<bool> onChanged;
  const SegementChoice({super.key, required this.add, required this.onChanged});
  @override
  Widget build(BuildContext context) => SegmentedButton<bool>(segments: const [
        ButtonSegment(value: true, label: Text('Restock')),
        ButtonSegment(value: false, label: Text('Deduct'))
      ], selected: {
        add
      }, onSelectionChanged: (v) => onChanged(v.first));
}
