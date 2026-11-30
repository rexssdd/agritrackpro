import 'package:flutter/material.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../../models/entities.dart';
import '../../services/store_repository.dart';
import '../../utils/formatters.dart';
import '../../widgets/feedback.dart';
import 'receipts_view.dart';
import '../../widgets/agri_ui.dart';
import '../../widgets/agri_page.dart';
import '../../widgets/product_card.dart';
import '../../app/theme.dart';

class SalesView extends StatefulWidget {
  final StoreRepository repo;
  const SalesView({super.key, required this.repo});
  @override
  State<SalesView> createState() => _SalesViewState();
}

class _SalesViewState extends State<SalesView> {
  late final _products = widget.repo.watchProducts();
  late final _receipts = widget.repo.watchReceipts();
  final cart = <String, CartLine>{};
  final customer = TextEditingController(), paid = TextEditingController();
  final reference = TextEditingController();
  bool paymentVerified = false;
  String? requestId;
  String method = 'Cash';
  bool saving = false;
  String search = '';
  @override
  void dispose() {
    customer.dispose();
    paid.dispose();
    reference.dispose();
    super.dispose();
  }

  double get previewTotal =>
      cart.values.fold(0, (v, l) => v + l.product.price * l.quantity);
  Future<void> checkout() async {
    setState(() => saving = true);
    try {
      final amount = double.tryParse(paid.text);
      if (amount == null || !amount.isFinite || amount < 0) {
        throw const FormatException('Enter a valid amount received.');
      }
      if (method != 'Cash' &&
          (!paymentVerified || reference.text.trim().isEmpty)) {
        throw const FormatException(
            'Verify the payment and enter its reference number.');
      }
      requestId ??= widget.repo.newRequestId();
      final id = await widget.repo.checkout(cart.values.toList(),
          method: method,
          amountPaid: amount,
          customer: customer.text,
          paymentReference: reference.text,
          paymentVerified: paymentVerified,
          requestId: requestId);
      if (!mounted) return;
      setState(() => cart.clear());
      paid.clear();
      customer.clear();
      reference.clear();
      paymentVerified = false;
      requestId = null;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Payment saved • Receipt $id')));
    } catch (e) {
      if (e is FirebaseFunctionsException &&
          ['invalid-argument', 'permission-denied', 'unauthenticated']
              .contains(e.code)) {
        requestId = null;
      }
      if (mounted) errorMessage(context, e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Product>>(
      stream: _products,
      builder: (context, s) {
        if (s.hasError) {
          return const Center(
              child: Text(
                  'Unable to load products. Check your connection and access.'));
        }
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final available = s.data!
            .where((p) =>
                p.active &&
                p.stock > 0 &&
                p.name.toLowerCase().contains(search.toLowerCase()))
            .toList();
        return Column(children: [
          if (requestId != null && !saving)
            MaterialBanner(
              content: const Text(
                  'The result could not be confirmed. Retry this same transaction to avoid duplicate charges.'),
              actions: [
                TextButton(
                    onPressed: checkout, child: const Text('Retry transaction'))
              ],
            ),
          Expanded(
              child: AbsorbPointer(
                  absorbing: saving || requestId != null,
                  child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const AgriHero(
                                title: 'New sale',
                                subtitle: 'Search, add products, and check out',
                                icon: Icons.point_of_sale_outlined,
                                compact: true),
                            const SizedBox(height: 12),
                            TextField(
                                decoration: const InputDecoration(
                                    prefixIcon: Icon(Icons.search),
                                    hintText: 'Find a product'),
                                onChanged: (v) => setState(() => search = v)),
                            const SizedBox(height: 10),
                            const AgriSectionTitle('Available products'),
                            if (available.isEmpty)
                              const AgriEmptyState(
                                  title: 'No available products',
                                  message:
                                      'Try a different search or check current stock.',
                                  icon: Icons.inventory_2_outlined),
                            ProductGrid(
                                itemCount: available.length,
                                itemBuilder: (context, index) {
                                  final p = available[index];
                                  return ProductCard(
                                      key: ValueKey(p.id),
                                      product: p,
                                      footer: FilledButton.icon(
                                          icon: const Icon(Icons.add_circle,
                                              size: 18),
                                          label: const Text('Add to cart'),
                                          onPressed: (cart[p.id]?.quantity ??
                                                      0) >=
                                                  p.stock
                                              ? null
                                              : () => setState(() {
                                                    final line = cart[p.id];
                                                    if (line == null) {
                                                      cart[p.id] = CartLine(p);
                                                    } else if (line.quantity <
                                                        p.stock) {
                                                      line.quantity++;
                                                    }
                                                  })));
                                }),
                            const SizedBox(height: 16),
                            const AgriSectionTitle('Cart'),
                            if (cart.isEmpty)
                              const Card(
                                  child: ListTile(
                                      title: Text('Tap + to add products'))),
                            ...cart.values.map((l) => Card(
                                child: ProductSummary(
                                    product: l.product,
                                    subtitle:
                                        '${l.quantity} × ${peso(l.product.price)}',
                                    controls: ProductQuantityControl(
                                        quantity: l.quantity,
                                        onRemove: () => setState(() {
                                              if (l.quantity <= 1) {
                                                cart.remove(l.product.id);
                                              } else {
                                                l.quantity--;
                                              }
                                            }),
                                        onAdd: l.quantity >= l.product.stock
                                            ? null
                                            : () => setState(
                                                () => l.quantity++))))),
                            const SizedBox(height: 10),
                            const AgriSectionTitle('Order summary'),
                            Card(
                                child: Padding(
                                    padding: const EdgeInsets.all(18),
                                    child: Column(children: [
                                      Row(children: [
                                        const Expanded(child: Text('Subtotal')),
                                        Text(peso(previewTotal)),
                                      ]),
                                      const SizedBox(height: 8),
                                      Row(children: [
                                        const Expanded(child: Text('Discount')),
                                        Text(peso(0)),
                                      ]),
                                      const Divider(height: 24),
                                      Row(children: [
                                        const Expanded(
                                            child: Text('Total amount',
                                                style: TextStyle(
                                                    fontWeight:
                                                        FontWeight.w800))),
                                        Text(peso(previewTotal),
                                            style: const TextStyle(
                                                color: AgriTheme.darkGreen,
                                                fontSize: 22,
                                                fontWeight: FontWeight.w800)),
                                      ]),
                                    ]))),
                            const SizedBox(height: 12),
                            TextField(
                                controller: customer,
                                decoration: const InputDecoration(
                                    labelText: 'Customer name (optional)')),
                            const SizedBox(height: 10),
                            const AgriSectionTitle('Payment method'),
                            Wrap(spacing: 8, children: [
                              for (final option in const [
                                'Cash',
                                'Bank transfer'
                              ])
                                ChoiceChip(
                                    label: Text(option),
                                    selected: method == option,
                                    onSelected: (_) => setState(() {
                                          method = option;
                                          paymentVerified = false;
                                        })),
                            ]),
                            const SizedBox(height: 10),
                            const Text(
                                'GCash purchases use customer orders with payment proof and owner verification.'),
                            TextField(
                                controller: paid,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                decoration: const InputDecoration(
                                    labelText: 'Amount received (₱)')),
                            const SizedBox(height: 16),
                            if (method != 'Cash') ...[
                              TextField(
                                  controller: reference,
                                  decoration: const InputDecoration(
                                      labelText: 'Payment reference number')),
                              CheckboxListTile(
                                  value: paymentVerified,
                                  onChanged: (value) => setState(
                                      () => paymentVerified = value ?? false),
                                  title: const Text(
                                      'I verified this payment in the receiving account')),
                            ],
                            FilledButton.icon(
                                onPressed:
                                    cart.isEmpty || saving ? null : checkout,
                                icon: const Icon(Icons.check_circle),
                                label: Text(saving
                                    ? 'Saving transaction…'
                                    : 'Complete sale')),
                            const SizedBox(height: 24),
                            const AgriSectionTitle('Recent payments'),
                            StreamBuilder<List<Sale>>(
                                stream: _receipts,
                                builder: (context, ss) {
                                  if (!ss.hasData) return const SizedBox();
                                  return Column(
                                      children: ss.data!
                                          .take(10)
                                          .map((x) => Card(
                                              child: ListTile(
                                                  title: Text(peso(x.total)),
                                                  subtitle: Text(
                                                      '${stamp(x.createdAt)} • ${x.method}'),
                                                  trailing: Text(
                                                      '${x.items.length} items'),
                                                  onTap: () =>
                                                      showReceipt(context, x))))
                                          .toList());
                                })
                          ])))),
        ]);
      });
}
