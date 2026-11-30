import 'package:flutter/material.dart';
import '../../models/payment_models.dart';
import '../../models/entities.dart';
import '../../services/store_repository.dart';
import '../../widgets/agri_ui.dart';
import '../../widgets/app_logo.dart';
import '../../utils/formatters.dart';
import '../../widgets/product_card.dart';
import '../../widgets/agri_farm_background.dart';

class CustomerDashboardView extends StatefulWidget {
  const CustomerDashboardView(
      {super.key,
      required this.repo,
      required this.onShop,
      required this.onOrders});
  final StoreRepository repo;
  final VoidCallback onShop;
  final VoidCallback onOrders;

  @override
  State<CustomerDashboardView> createState() => _CustomerDashboardViewState();
}

class _CustomerDashboardViewState extends State<CustomerDashboardView> {
  late final _products = widget.repo.watchProducts();
  late Stream<List<CustomerOrder>> _orders = widget.repo.watchCustomerOrders();
  String search = '';
  String category = 'All';

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            const AppLogo(size: 42),
            const SizedBox(width: 10),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('AgriTrack Pro',
                      style: Theme.of(context).textTheme.titleLarge),
                  Text('Everything your farm needs',
                      style: Theme.of(context).textTheme.bodySmall),
                ])),
            IconButton.filledTonal(
                tooltip: 'Open shop',
                onPressed: widget.onShop,
                icon: const Icon(Icons.shopping_cart_outlined)),
          ]),
          const SizedBox(height: 18),
          TextField(
            onChanged: (value) => setState(() => search = value),
            decoration: const InputDecoration(
                hintText: 'Search farm products',
                prefixIcon: Icon(Icons.search)),
          ),
          const SizedBox(height: 12),
          AgriFarmBackground(
            banner: true,
            borderRadius: BorderRadius.circular(24),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(children: [
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      const Text('Farm supplies\nfor better yield',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              height: 1.15,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 10),
                      FilledButton.tonalIcon(
                          onPressed: widget.onShop,
                          icon: const Icon(Icons.arrow_forward, size: 18),
                          label: const Text('Shop now')),
                    ])),
                const Icon(Icons.grass, color: Color(0xFFADE6A6), size: 76),
              ]),
            ),
          ),
          const AgriSectionTitle('Explore categories'),
          SizedBox(
              height: 88,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _category('All', Icons.apps),
                  _category('Fertilizer', Icons.eco_outlined),
                  _category('Pesticide', Icons.bug_report_outlined),
                  _category('Herbicide', Icons.grass_outlined),
                  _category('Fungicide', Icons.spa_outlined),
                ],
              )),
          AgriSectionTitle('Featured products',
              action: TextButton(
                  onPressed: widget.onShop, child: const Text('See all'))),
          StreamBuilder<List<Product>>(
            stream: _products,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Card(
                    child: ListTile(title: Text('Unable to load products')));
              }
              if (!snapshot.hasData) {
                return const LinearProgressIndicator();
              }
              final products = snapshot.data!
                  .where((product) =>
                      product.active &&
                      product.stock > 0 &&
                      (category == 'All' ||
                          product.category.toLowerCase() ==
                              category.toLowerCase() ||
                          (category == 'Pesticide' &&
                              product.category.toLowerCase() ==
                                  'insecticide')) &&
                      '${product.name} ${product.category}'
                          .toLowerCase()
                          .contains(search.toLowerCase()))
                  .take(4)
                  .toList();
              if (products.isEmpty) {
                return const Card(
                    child: ListTile(title: Text('No matching products')));
              }

              return ProductGrid(
                  itemCount: products.length,
                  itemBuilder: (context, index) => ProductCard(
                      product: products[index],
                      onTap: widget.onShop,
                      footer: FilledButton(
                          onPressed: widget.onShop,
                          child: const Text('View in shop'))));
            },
          ),
          const AgriSectionTitle('Recent orders'),
          StreamBuilder<List<CustomerOrder>>(
            stream: _orders,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Card(
                    child: ListTile(
                        title: const Text('Unable to load orders'),
                        subtitle: const Text('Please try again in a moment.'),
                        trailing: TextButton(
                            onPressed: () => setState(() =>
                                _orders = widget.repo.watchCustomerOrders()),
                            child: const Text('Retry'))));
              }
              if (!snapshot.hasData) {
                return const LinearProgressIndicator();
              }
              if (snapshot.data!.isEmpty) {
                return Card(
                    child: ListTile(
                        leading: const Icon(Icons.receipt_long_outlined),
                        title: const Text('No orders yet'),
                        subtitle:
                            const Text('Your purchases will appear here.'),
                        onTap: widget.onShop));
              }
              return Column(children: [
                for (final order in snapshot.data!.take(3))
                  Card(
                      child: ListTile(
                          leading: const Icon(Icons.local_shipping_outlined),
                          title: Text(peso(order.total)),
                          subtitle: Text(
                              '${paymentLabel(order.paymentStatus)} · ${orderLabel(order.orderStatus)}'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: widget.onOrders)),
                TextButton(
                    onPressed: widget.onOrders,
                    child: const Text('View all orders')),
              ]);
            },
          ),
        ],
      ));

  Widget _category(String label, IconData icon) => Padding(
        padding: const EdgeInsets.only(right: 10),
        child: InkWell(
          onTap: () => setState(() => category = label),
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
              width: 76,
              child: Column(children: [
                CircleAvatar(
                    backgroundColor: category == label
                        ? const Color(0xFF00672E)
                        : const Color(0xFFE8F5E9),
                    child: Icon(icon,
                        color: category == label
                            ? Colors.white
                            : const Color(0xFF00672E))),
                const SizedBox(height: 5),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w600)),
              ])),
        ),
      );
}
