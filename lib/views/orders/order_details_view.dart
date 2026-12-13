import 'package:flutter/material.dart';
import '../../models/entities.dart';
import '../../models/payment_models.dart';
import '../../services/store_repository.dart';
import '../../utils/formatters.dart';
import '../../widgets/agri_page.dart';
import '../../widgets/feedback.dart';
import '../../widgets/payment_image.dart';
import '../customer/gcash_payment_panel.dart';
import '../payments/receipt_view.dart';

class OrderDetailsView extends StatefulWidget {
  const OrderDetailsView(
      {super.key,
      required this.repo,
      required this.orderId,
      required this.customer,
      this.owner = false});
  final StoreRepository repo;
  final String orderId;
  final bool customer, owner;
  @override
  State<OrderDetailsView> createState() => _OrderDetailsViewState();
}

class _OrderDetailsViewState extends State<OrderDetailsView> {
  late final orders = widget.repo.watchOrder(widget.orderId);
  bool busy = false;
  final requestIds = <String, String>{};
  Future<void> run(String key, Future<void> Function(String) operation) async {
    setState(() => busy = true);
    final id = requestIds.putIfAbsent(key, widget.repo.newRequestId);
    try {
      await operation(id);
      requestIds.remove(key);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(paymentErrorText(error))));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> verify(CustomerOrder order, bool approve) async {
    final reason = TextEditingController();
    final form = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: Text(approve ? 'Confirm Payment' : 'Reject Payment'),
              content: approve
                  ? Text(
                      'Open your GCash app independently. Have you received ${peso(order.total)} with reference ${order.paymentReference}?\n\nA screenshot or reference number alone does not confirm receipt of money.')
                  : Form(
                      key: form,
                      child: TextFormField(
                          controller: reason,
                          maxLength: 500,
                          maxLines: 4,
                          decoration: const InputDecoration(
                              labelText: 'Rejection reason'),
                          validator: (value) => (value ?? '').trim().isEmpty
                              ? 'A rejection reason is required'
                              : null)),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () {
                      if (approve || form.currentState!.validate()) {
                        Navigator.pop(context, true);
                      }
                    },
                    child: Text(
                        approve ? 'Yes, payment received' : 'Reject Payment'))
              ],
            ));
    final rejectionReason = reason.text.trim();
    // Wait for the dialog's dismissal animation before disposing its controller.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    reason.dispose();
    if (confirmed != true || !mounted) return;
    await run(
        '${order.proofId}:$approve:$rejectionReason',
        (id) => widget.repo.verifyGcashPayment(order,
            approve: approve, reason: rejectionReason, requestId: id));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Order details')),
      body: StreamBuilder<CustomerOrder?>(
          stream: orders,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(
                  child: Text(
                      'Unable to load this order. Check your connection and access.'));
            }
            if (!snapshot.hasData) {
              return Center(
                  child: snapshot.connectionState == ConnectionState.waiting
                      ? const CircularProgressIndicator()
                      : const Text('Order not found.'));
            }
            final order = snapshot.data!;
            final pending = order.paymentStatus == 'pending_verification';
            final next = {
              'payment_confirmed': 'processing',
              'processing': 'ready',
              'ready': 'completed'
            }[order.orderStatus];
            return ListView(padding: const EdgeInsets.all(20), children: [
              AgriPageHeader(
                  title: orderLabel(order.orderStatus),
                  subtitle: 'Order ${order.id}',
                  icon: Icons.shopping_bag_outlined),
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Customer: ${order.customerName}'),
                            if (order.customerEmail.isNotEmpty)
                              Text(order.customerEmail),
                            Text('Placed: ${stamp(order.createdAt)}'),
                            Text('Fulfillment: ${order.deliveryMode}'),
                            if (order.scheduleMessage.isNotEmpty)
                              Text(order.scheduleMessage,
                                  style: const TextStyle(color: Colors.orange)),
                            if (order.address.isNotEmpty)
                              Text('Address: ${order.address}'),
                            Text('Payment method: ${order.paymentMethod}'),
                            Text(
                                'Payment status: ${paymentLabel(order.paymentStatus)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            if (order.paymentReference.isNotEmpty)
                              SelectableText(
                                  'GCash reference: ${order.paymentReference}'),
                            if (order.proofId.isNotEmpty)
                              Text('Submitted: ${stamp(order.submittedAt)}'),
                            if (order.verifiedByName.isNotEmpty)
                              Text(
                                  'Verified by: ${order.verifiedByName}\nConfirmed: ${stamp(order.verifiedAt)}'),
                            if (order.rejectionReason.isNotEmpty)
                              Text('Rejection reason: ${order.rejectionReason}',
                                  style: TextStyle(
                                      color:
                                          Theme.of(context).colorScheme.error)),
                            const Divider(height: 28),
                            for (final item in order.items)
                              Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Text(
                                      '${item['name']}\n${item['quantity']} × ${peso(n(item['price']).toDouble())} = ${peso(n(item['subtotal']).toDouble())}')),
                            const Divider(),
                            Text('Total: ${peso(order.total)}',
                                style: Theme.of(context).textTheme.titleLarge),
                          ]))),
              if (order.proofId.isNotEmpty && (widget.customer || widget.owner))
                PaymentProofCard(
                    key: ValueKey(order.proofId),
                    repo: widget.repo,
                    order: order),
              if (widget.customer &&
                  order.paymentMethod == 'GCash' &&
                  ['pending', 'rejected'].contains(order.paymentStatus))
                GcashPaymentPanel(
                    key: ValueKey(
                        '${order.id}:${order.proofId}:${order.paymentStatus}'),
                    repo: widget.repo,
                    order: order),
              if (widget.owner && order.paymentMethod == 'GCash' && pending)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                  'Check the actual incoming payment in your GCash app before approving.'),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                  onPressed:
                                      busy ? null : () => verify(order, true),
                                  icon: const Icon(Icons.check_circle_outline),
                                  label: const Text('Confirm Payment')),
                              OutlinedButton(
                                  onPressed:
                                      busy ? null : () => verify(order, false),
                                  child: const Text('Reject Payment')),
                            ]))),
              if (widget.owner &&
                  order.paymentMethod == 'Cash' &&
                  order.status == 'pending')
                FilledButton(
                    onPressed: busy
                        ? null
                        : () => run('approve-cash',
                            (_) => widget.repo.approveCashOrder(order.id)),
                    child: const Text('Approve order')),
              if (!widget.customer &&
                  order.paymentMethod == 'Cash' &&
                  order.status == 'approved' &&
                  order.paymentStatus != 'paid')
                FilledButton(
                    onPressed: busy
                        ? null
                        : () async {
                            final yes = await showDialog<bool>(
                                context: context,
                                builder: (context) => AlertDialog(
                                        title: const Text('Cash received?'),
                                        content: Text(
                                            'Confirm receipt of ${peso(order.total)} before completing the cash order.'),
                                        actions: [
                                          TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(context, false),
                                              child: const Text('Cancel')),
                                          FilledButton(
                                              onPressed: () =>
                                                  Navigator.pop(context, true),
                                              child: const Text(
                                                  'Confirm cash received'))
                                        ]));
                            if (yes == true && mounted) {
                              await run(
                                  'cash',
                                  (_) => widget.repo
                                      .confirmCustomerOrder(order.id));
                            }
                          },
                    child: const Text('Confirm cash received')),
              if (order.receiptId.isNotEmpty)
                OutlinedButton.icon(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) => ReceiptView(
                                repo: widget.repo,
                                receiptId: order.receiptId))),
                    icon: const Icon(Icons.receipt_long_outlined),
                    label: const Text('View Receipt')),
              if (widget.owner && order.paymentMethod == 'GCash') ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                    onPressed: busy ||
                            order.paymentStatus != 'paid' ||
                            next == null
                        ? null
                        : () => run(
                            next,
                            (id) => widget.repo
                                .advanceOrder(order.id, next, requestId: id)),
                    icon: const Icon(Icons.local_shipping_outlined),
                    label: Text(next == 'ready'
                        ? 'Mark Ready for Pickup or Delivery'
                        : next == 'completed'
                            ? 'Complete Order'
                            : 'Process Order')),
                if (order.paymentStatus != 'paid')
                  const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                          'Order processing unlocks after the owner confirms payment.')),
              ],
              if (busy) const LinearProgressIndicator(),
            ]);
          }));
}

class PaymentProofCard extends StatefulWidget {
  const PaymentProofCard({super.key, required this.repo, required this.order});
  final StoreRepository repo;
  final CustomerOrder order;
  @override
  State<PaymentProofCard> createState() => _PaymentProofCardState();
}

class _PaymentProofCardState extends State<PaymentProofCard> {
  late final proof =
      widget.repo.watchPaymentProof(widget.order.id, widget.order.proofId);
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(20),
          child: StreamBuilder(
              stream: proof,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Text('You cannot access this payment proof.');
                }
                if (!snapshot.hasData) return const LinearProgressIndicator();
                final image = snapshot.data!['imageBase64'] as String? ?? '';
                return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Payment proof',
                          style: Theme.of(context).textTheme.titleLarge),
                      if (snapshot.data!['amount'] is num)
                        Text(
                            'Reported amount: ${peso(n(snapshot.data!['amount']).toDouble())}'),
                      const SizedBox(height: 12),
                      PaymentImage(image, height: 320),
                      TextButton.icon(
                          onPressed: () => showDialog<void>(
                              context: context,
                              builder: (context) => Dialog.fullscreen(
                                  child: Scaffold(
                                      appBar: AppBar(
                                          title: const Text('Payment proof')),
                                      body: InteractiveViewer(
                                          minScale: 0.5,
                                          maxScale: 8,
                                          child: Center(
                                              child: PaymentImage(image,
                                                  height:
                                                      MediaQuery.sizeOf(context)
                                                              .height -
                                                          100)))))),
                          icon: const Icon(Icons.zoom_in),
                          label: const Text('View full proof')),
                    ]);
              })));
}
