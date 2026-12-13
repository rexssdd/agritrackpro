import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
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
  final DateTime Function() now;
  const SalesView({super.key, required this.repo, this.now = DateTime.now});
  @override
  State<SalesView> createState() => _SalesViewState();
}

class _SalesViewState extends State<SalesView> {
  late final _products = widget.repo.watchProducts();
  late final _receipts = widget.repo.watchReceipts();
  late final StreamSubscription<StoreHours> _hoursSubscription;
  late Timer _clock;
  StoreHours? _hours;
  bool _hoursUnavailable = false;
  final cart = <String, CartLine>{};
  final _paymentSection = GlobalKey();
  final customer = TextEditingController(), paid = TextEditingController();
  final reference = TextEditingController();
  bool paymentVerified = false;
  String? requestId;
  String method = 'Cash';
  bool saving = false;
  String search = '';
  @override
  void initState() {
    super.initState();
    _hoursSubscription =
        widget.repo.watchStoreHours().map(StoreHours.fromDoc).listen(
              (hours) => setState(() {
                _hours = hours;
                _hoursUnavailable = false;
              }),
              onError: (Object _) => setState(() => _hoursUnavailable = true),
            );
    _refreshAtNextMinute();
  }

  void _refreshAtNextMinute() {
    const minute = Duration.millisecondsPerMinute;
    final elapsed = widget.now().millisecondsSinceEpoch % minute;
    _clock = Timer(Duration(milliseconds: minute - elapsed), () {
      setState(() {});
      _refreshAtNextMinute();
    });
  }

  @override
  void dispose() {
    _hoursSubscription.cancel();
    _clock.cancel();
    customer.dispose();
    paid.dispose();
    reference.dispose();
    super.dispose();
  }

  double get previewTotal =>
      cart.values.fold(0, (v, l) => v + l.product.price * l.quantity);

  void _goToPayment() {
    final payment = _paymentSection.currentContext;
    if (payment == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    Scrollable.ensureVisible(payment,
        alignment: 0.08,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut);
  }

  String? get _checkoutBlockReason {
    if (_hoursUnavailable) return 'Store hours unavailable';
    final hours = _hours;
    if (hours == null) return 'Checking store hours';
    return hours.isOpen(StoreHours.philippineTime(widget.now()))
        ? null
        : 'Store is closed';
  }

  Future<void> checkout() async {
    final blocked = _checkoutBlockReason;
    if (blocked != null) {
      setState(() {});
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(blocked)));
      return;
    }
    setState(() => saving = true);
    try {
      final amount = double.tryParse(paid.text);
      if (amount == null || !amount.isFinite || amount < 0) {
        throw const FormatException('Enter a valid amount received.');
      }
      if ((amount * 100).roundToDouble() <
          (previewTotal * 100).roundToDouble()) {
        throw const FormatException('Amount received is insufficient.');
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
      await _showSavedReceipt(id);
    } catch (e) {
      if (e is FormatException ||
          e is StateError ||
          e is FirebaseException &&
              [
                'invalid-argument',
                'permission-denied',
                'unauthenticated',
                'not-found'
              ].contains(e.code)) {
        requestId = null;
      }
      if (mounted) errorMessage(context, e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _showSavedReceipt(String id) async {
    try {
      final receipt = await widget.repo.getReceipt(id);
      if (mounted) showReceipt(context, receipt);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Sale saved. Receipt $id is available in Receipts.'),
        ));
      }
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
        final checkoutBlockReason = _checkoutBlockReason;
        final itemCount =
            cart.values.fold(0, (total, line) => total + line.quantity);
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
                    onPressed: checkoutBlockReason == null ? checkout : null,
                    child: const Text('Retry transaction'))
              ],
            ),
          Expanded(
              child: Stack(children: [
            AbsorbPointer(
                absorbing: saving || requestId != null,
                child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                        16, 16, 16, itemCount == 0 ? 16 : 88),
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
                                                    p.stock ||
                                                (!cart.containsKey(p.id) &&
                                                    cart.length >=
                                                        StoreRepository
                                                            .maxCheckoutProducts)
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
                          if (cart.length >=
                              StoreRepository.maxCheckoutProducts)
                            const Text(
                                'This sale has the maximum of two different products.'),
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
                                          : () =>
                                              setState(() => l.quantity++))))),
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
                          KeyedSubtree(
                            key: _paymentSection,
                            child: const AgriSectionTitle('Payment method'),
                          ),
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
                              onPressed: cart.isEmpty ||
                                      saving ||
                                      checkoutBlockReason != null
                                  ? null
                                  : checkout,
                              icon: const Icon(Icons.check_circle),
                              label: Text(checkoutBlockReason ??
                                  (saving
                                      ? 'Saving transaction…'
                                      : 'Complete sale'))),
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
                        ]))),
            if (itemCount > 0)
              PositionedDirectional(
                end: 16,
                bottom: 16,
                child: FloatingActionButton.extended(
                  heroTag: null,
                  tooltip: 'Go to payment',
                  onPressed: saving ? null : _goToPayment,
                  icon: const Icon(Icons.shopping_cart_outlined),
                  label: Text(
                      'Cart · $itemCount ${itemCount == 1 ? 'item' : 'items'}'),
                ),
              ),
          ])),
        ]);
      });
}
