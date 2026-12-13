import 'dart:async';

import 'package:flutter/material.dart';
import '../models/entities.dart';
import '../models/payment_models.dart';
import '../services/store_repository.dart';
import '../utils/formatters.dart';
import 'feedback.dart';
import 'product_card.dart';

class CheckoutDialog extends StatefulWidget {
  const CheckoutDialog({
    super.key,
    required this.repo,
    required this.cart,
    this.now = DateTime.now,
  });
  final StoreRepository repo;
  final List<CartLine> cart;
  final DateTime Function() now;
  @override
  State<CheckoutDialog> createState() => _CheckoutDialogState();
}

class _CheckoutDialogState extends State<CheckoutDialog> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(), address = TextEditingController();
  late final settings = widget.repo.watchGcashSettings();
  late final hours = widget.repo.watchStoreHours().map(StoreHours.fromDoc);
  late final Timer _clock;
  String delivery = 'Pickup', payment = 'Cash';
  String? requestId;
  bool busy = false, locked = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _clock =
        Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _clock.cancel();
    name.dispose();
    address.dispose();
    super.dispose();
  }

  bool _isOpen(StoreHours hours) =>
      hours.isOpen(StoreHours.philippineTime(widget.now()));

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      locked = true;
      error = null;
    });
    requestId ??= widget.repo.newRequestId();
    try {
      final id = await widget.repo.createCustomerOrder(widget.cart,
          deliveryMode: delivery,
          paymentMethod: payment,
          customerName: name.text.trim(),
          address: address.text.trim(),
          requestId: requestId);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = paymentErrorText(e);
          busy = false;
          locked = paymentNeedsRetry(e);
          if (!locked) requestId = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<StoreHours>(
        stream: hours,
        builder: (context, snapshot) {
          final storeHours = snapshot.data;
          final status = snapshot.hasError
              ? 'Store hours unavailable'
              : storeHours == null
                  ? 'Checking store hours'
                  : null;
          final orderLimit = widget.cart.length >
                  StoreRepository.maxCashOrderProducts
              ? 'Orders can contain up to ${StoreRepository.maxCashOrderProducts} different products. Remove an item from your cart.'
              : null;
          final closed = storeHours != null && !_isOpen(storeHours);
          return StreamBuilder(
            stream: settings,
            builder: (context, snapshot) {
              final available = !snapshot.hasError &&
                  GcashSettings(snapshot.data?.data() ?? {}).available;
              final paymentStatus = payment == 'GCash' && !available && !locked
                  ? 'GCash is unavailable. Choose Cash to continue.'
                  : null;
              return _dialog(
                  status ?? orderLimit ?? paymentStatus, closed, available);
            },
          );
        },
      );

  Widget _dialog(String? status, bool closed, bool available) => PopScope(
      canPop: !busy,
      child: AlertDialog(
        title: const Text('Review your order'),
        content: SizedBox(
            width: 480,
            child: Form(
                key: form,
                child: SingleChildScrollView(
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      for (final line in widget.cart)
                        ProductSummary(
                            product: line.product,
                            subtitle:
                                '${line.quantity} × ${peso(line.product.price)} = ${peso(line.quantity * line.product.price)}'),
                      const Divider(),
                      Text(
                          'Total: ${peso(widget.cart.fold<double>(0, (sum, l) => sum + l.quantity * l.product.price))}',
                          style: Theme.of(context).textTheme.titleLarge),
                      const Text(
                          'The server validates current prices and stock when you place the order.'),
                      if (closed)
                        const Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: Text(StoreHours.closedOrderMessage),
                        ),
                      if (payment == 'Cash')
                        const Text(
                            'Your order stays pending until the owner approves it.'),
                      const SizedBox(height: 16),
                      TextFormField(
                          controller: name,
                          enabled: !locked,
                          maxLength: 120,
                          decoration:
                              const InputDecoration(labelText: 'Customer name'),
                          validator: (v) => (v ?? '').trim().isEmpty
                              ? 'Enter your name'
                              : null),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: delivery,
                          decoration:
                              const InputDecoration(labelText: 'Fulfillment'),
                          items: const [
                            DropdownMenuItem(
                                value: 'Pickup', child: Text('Pickup')),
                            DropdownMenuItem(
                                value: 'Cash on delivery',
                                child: Text('Delivery'))
                          ],
                          onChanged: locked
                              ? null
                              : (v) => setState(() => delivery = v!)),
                      if (delivery != 'Pickup')
                        Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: TextFormField(
                                controller: address,
                                enabled: !locked,
                                maxLength: 500,
                                decoration: const InputDecoration(
                                    labelText: 'Delivery address'),
                                validator: (v) => (v ?? '').trim().isEmpty
                                    ? 'Enter your delivery address'
                                    : null)),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: payment,
                          decoration: const InputDecoration(
                              labelText: 'Payment method'),
                          items: [
                            const DropdownMenuItem(
                                value: 'Cash', child: Text('Cash')),
                            DropdownMenuItem(
                                value: 'GCash',
                                enabled: available,
                                child: Text(available
                                    ? 'GCash'
                                    : 'GCash (unavailable)'))
                          ],
                          onChanged: locked
                              ? null
                              : (v) => setState(() => payment = v!)),
                      if (payment == 'GCash')
                        const Padding(
                            padding: EdgeInsets.only(top: 12),
                            child: Text(
                                'Continue to the owner’s QR code. Pay in your GCash app, then upload proof for owner verification.')),
                      if (status != null || error != null)
                        Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(status ??
                                (locked
                                    ? '$error\nRetry uses the same order request.'
                                    : error!))),
                    ])))),
        actions: [
          TextButton(
              onPressed: busy ? null : () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: busy || status != null ? null : submit,
              child: Text(busy
                  ? 'Placing order…'
                  : locked
                      ? 'Retry order'
                      : payment == 'GCash'
                          ? 'Continue to GCash QR'
                          : 'Place order'))
        ],
      ));
}
