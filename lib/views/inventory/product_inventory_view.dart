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
  final _restoring = <String>{};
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
        imageUrl: product.imageUrl,
        active: false,
      ));
    } catch (error) {
      if (mounted) errorMessage(context, error);
    }
  }

  Future<void> unarchive(Product product) async {
    setState(() => _restoring.add(product.id));
    try {
      await widget.repo.unarchiveProduct(product.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${product.name} was unarchived.')),
        );
      }
    } catch (error) {
      if (mounted) errorMessage(context, error);
    } finally {
      if (mounted) setState(() => _restoring.remove(product.id));
    }
  }

  Future<void> adjust(Product product) async {
    final form = GlobalKey<FormState>();
    var quantity = '';
    var reason = '';
    var restock = true;
    var review = false;
    var saving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) {
          final delta =
              (int.tryParse(quantity.trim()) ?? 0) * (restock ? 1 : -1);
          return PopScope(
            canPop: !saving,
            child: AlertDialog(
              scrollable: true,
              title: Text(review
                  ? 'Preview stock adjustment'
                  : 'Adjust ${product.name}'),
              content: review
                  ? Text(
                      '${restock ? 'Add' : 'Deduct'} ${delta.abs()} ${product.unit} for ${product.name}\n\n'
                      'Reason: ${reason.trim()}\nStock after change: ${product.stock + delta}',
                    )
                  : Form(
                      key: form,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SegementChoice(
                              add: restock,
                              onChanged: (value) =>
                                  update(() => restock = value)),
                          const SizedBox(height: 12),
                          TextFormField(
                            initialValue: quantity,
                            keyboardType: TextInputType.number,
                            decoration:
                                const InputDecoration(labelText: 'Quantity'),
                            onChanged: (value) => quantity = value,
                            validator: (value) {
                              final count = int.tryParse(value?.trim() ?? '');
                              if (count == null || count <= 0) {
                                return 'Enter a positive whole number';
                              }
                              if (!restock && count > product.stock) {
                                return 'Only ${product.stock} ${product.unit} in stock';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            initialValue: reason,
                            decoration: const InputDecoration(
                                labelText: 'Reason / supplier'),
                            onChanged: (value) => reason = value,
                            validator: (value) => (value ?? '').trim().isEmpty
                                ? 'Enter a reason'
                                : null,
                          ),
                        ],
                      ),
                    ),
              actions: [
                TextButton(
                  onPressed: saving
                      ? null
                      : () {
                          if (review) {
                            update(() => review = false);
                          } else {
                            Navigator.pop(dialogContext);
                          }
                        },
                  child: Text(review ? 'Back to edit' : 'Cancel'),
                ),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (!review) {
                            if (form.currentState!.validate()) {
                              FocusManager.instance.primaryFocus?.unfocus();
                              update(() => review = true);
                            }
                            return;
                          }
                          update(() => saving = true);
                          try {
                            await widget.repo
                                .adjustStock(product, delta, reason.trim());
                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext);
                            }
                          } catch (error) {
                            if (dialogContext.mounted) {
                              update(() => saving = false);
                              errorMessage(dialogContext, error);
                            }
                          }
                        },
                  child: Text(saving
                      ? 'Saving...'
                      : review
                          ? 'Confirm adjustment'
                          : 'Review adjustment'),
                ),
              ],
            ),
          );
        },
      ),
    );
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
        final archived = widget.isOwner && stockFilter == 'Archived';
        final products = s.data!
            .where((p) =>
                (archived ? !p.active : p.active) &&
                (archived ||
                    stockFilter == 'All' ||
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
                for (final filter in [
                  'All',
                  'Low stock',
                  'Out of stock',
                  if (widget.isOwner) 'Archived',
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
                            enabled: !_restoring.contains(p.id),
                            onSelected: (value) {
                              if (value == 'edit') edit(p);
                              if (value == 'adjust') adjust(p);
                              if (value == 'archive') archive(p);
                              if (value == 'unarchive') unarchive(p);
                            },
                            itemBuilder: (_) => [
                                  if (widget.isOwner || widget.canEditProducts)
                                    const PopupMenuItem(
                                        value: 'edit',
                                        child: Text('Edit product')),
                                  if (p.active && widget.canAdjustStock)
                                    const PopupMenuItem(
                                        value: 'adjust',
                                        child: Text('Adjust stock')),
                                  if (p.active &&
                                      (widget.isOwner ||
                                          widget.canEditProducts))
                                    const PopupMenuItem(
                                        value: 'archive',
                                        child: Text('Archive product')),
                                  if (!p.active && widget.isOwner)
                                    const PopupMenuItem(
                                        value: 'unarchive',
                                        child: Text('Unarchive product')),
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
