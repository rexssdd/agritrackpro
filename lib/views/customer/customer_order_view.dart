import '../orders/order_details_view.dart';
import '../../widgets/checkout_dialog.dart';
import 'package:flutter/material.dart';
import '../../models/entities.dart';
import '../../services/store_repository.dart';
import '../../widgets/product_card.dart';
import '../../widgets/agri_ui.dart';
import '../../widgets/agri_page.dart';

class CustomerOrderView extends StatefulWidget {
  const CustomerOrderView({super.key, required this.repo});
  final StoreRepository repo;
  @override
  State<CustomerOrderView> createState() => _CustomerOrderViewState();
}

class _CustomerOrderViewState extends State<CustomerOrderView> {
  late final _products = widget.repo.watchProducts();
  final quantities = <String, int>{};
  String search = '';
  String category = 'All';
  bool submitting = false;
  Future<void> placeOrder(List<Product> products) async {
    final cart = products
        .where((p) => (quantities[p.id] ?? 0) > 0)
        .map((p) => CartLine(p, quantities[p.id]!))
        .toList();
    if (cart.isEmpty) return;
    final id = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => CheckoutDialog(repo: widget.repo, cart: cart));
    if (!mounted || id == null) return;
    setState(() => quantities.clear());
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) =>
            OrderDetailsView(repo: widget.repo, orderId: id, customer: true)));
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Product>>(
        stream: _products,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Unable to load products.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final categories = <String>[
            'All',
            ...{
              for (final p in snapshot.data!)
                if (p.active) p.category
            }
          ];
          final products = snapshot.data!
              .where((p) =>
                  p.active &&
                  p.stock > 0 &&
                  (category == 'All' || p.category == category) &&
                  '${p.name} ${p.category}'
                      .toLowerCase()
                      .contains(search.toLowerCase()))
              .toList();
          final count = quantities.values.fold<int>(0, (a, b) => a + b);
          return Column(children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: AgriHero(
                  title: 'Shop farm essentials',
                  subtitle: 'Quality supplies for every growing season',
                  icon: Icons.grass,
                  compact: true),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                onChanged: (v) => setState(() => search = v),
                decoration: const InputDecoration(
                    labelText: 'Search available products',
                    prefixIcon: Icon(Icons.search)),
              ),
            ),
            SizedBox(
                height: 46,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  itemCount: categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) => ChoiceChip(
                    label: Text(categories[index]),
                    selected: category == categories[index],
                    onSelected: (_) =>
                        setState(() => category = categories[index]),
                  ),
                )),
            Expanded(
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: products.isEmpty
                        ? const AgriEmptyState(
                            title: 'No products match your search',
                            message: 'Try another category or search term.',
                            icon: Icons.search_off)
                        : ProductGrid(
                            scrollable: true,
                            itemCount: products.length,
                            itemBuilder: (context, index) {
                              final p = products[index];
                              final quantity = quantities[p.id] ?? 0;
                              return ProductCard(
                                  key: ValueKey(p.id),
                                  product: p,
                                  footer: ProductQuantityControl(
                                      quantity: quantity,
                                      onRemove: quantity == 0
                                          ? null
                                          : () => setState(() =>
                                              quantities[p.id] = quantity - 1),
                                      onAdd: quantity >= p.stock
                                          ? null
                                          : () => setState(() =>
                                              quantities[p.id] =
                                                  quantity + 1)));
                            }))),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: submitting || count == 0
                      ? null
                      : () => placeOrder(snapshot.data!
                          .where((p) => p.active && p.stock > 0)
                          .toList()),
                  icon: const Icon(Icons.shopping_cart_checkout),
                  label: Text(submitting
                      ? 'Submitting…'
                      : 'Review cart ($count items)'),
                ),
              ),
            ),
          ]);
        },
      );
}
