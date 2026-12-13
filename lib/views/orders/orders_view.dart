import 'package:flutter/material.dart';
import '../../models/entities.dart';
import '../../models/payment_models.dart';
import '../../services/store_repository.dart';
import '../../utils/formatters.dart';
import '../../widgets/agri_page.dart';
import 'order_details_view.dart';

class OrdersView extends StatefulWidget {
  const OrdersView(
      {super.key,
      required this.repo,
      required this.customer,
      this.owner = false,
      this.verificationOnly = false,
      this.history = false});
  final StoreRepository repo;
  final bool customer, owner, verificationOnly, history;
  @override
  State<OrdersView> createState() => _OrdersViewState();
}

class _OrdersViewState extends State<OrdersView> {
  late Stream<List<CustomerOrder>> orders = widget.repo.watchCustomerOrders();
  String search = '', status = 'all';
  DateTimeRange? dates;

  void retry() => setState(() => orders = widget.repo.watchCustomerOrders());

  @override
  void didUpdateWidget(covariant OrdersView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repo != widget.repo) {
      orders = widget.repo.watchCustomerOrders();
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<CustomerOrder>>(
      stream: orders,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: AgriEmptyState(
                  title: 'Unable to load orders',
                  message: 'Please try again in a moment.',
                  icon: Icons.receipt_long_outlined,
                  action: FilledButton.icon(
                      onPressed: retry,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'))));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final filtered = snapshot.data!.where((order) {
          if (widget.verificationOnly &&
              (order.paymentMethod != 'GCash' ||
                  order.paymentStatus != 'pending_verification')) {
            return false;
          }
          if (status != 'all' && order.paymentStatus != status) return false;
          if (dates != null &&
              (order.createdAt.isBefore(dates!.start) ||
                  !order.createdAt
                      .isBefore(dates!.end.add(const Duration(days: 1))))) {
            return false;
          }
          return '${order.id} ${order.customerName} ${order.customerEmail} ${order.paymentReference} ${order.items.map((item) => item['name']).join(' ')}'
              .toLowerCase()
              .contains(search.toLowerCase());
        }).toList();
        return ListView(padding: const EdgeInsets.all(20), children: [
          AgriPageHeader(
              title: widget.verificationOnly
                  ? 'Payment verification'
                  : widget.history
                      ? 'Transaction history'
                      : widget.customer
                          ? 'My orders and receipts'
                          : 'Customer preorders',
              subtitle: widget.verificationOnly
                  ? 'Review submitted evidence and check your GCash account independently.'
                  : 'Search purchases, track payment and order status, and reopen receipts.',
              icon: Icons.receipt_long_outlined),
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    TextField(
                        decoration: const InputDecoration(
                            labelText:
                                'Search orders, customer, product or reference',
                            prefixIcon: Icon(Icons.search)),
                        onChanged: (value) => setState(() => search = value)),
                    const SizedBox(height: 12),
                    if (!widget.verificationOnly)
                      DropdownButtonFormField<String>(
                          initialValue: status,
                          decoration: const InputDecoration(
                              labelText: 'Payment status'),
                          items: [
                            const DropdownMenuItem(
                                value: 'all',
                                child: Text('All payment statuses')),
                            for (final value in [
                              'pending',
                              'pending_verification',
                              'paid',
                              'rejected'
                            ])
                              DropdownMenuItem(
                                  value: value,
                                  child: Text(paymentLabel(value))),
                          ],
                          onChanged: (value) =>
                              setState(() => status = value!)),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      OutlinedButton.icon(
                          onPressed: () async {
                            final chosen = await showDateRangePicker(
                                context: context,
                                firstDate: DateTime(2020),
                                lastDate:
                                    DateTime.now().add(const Duration(days: 1)),
                                initialDateRange: dates);
                            if (chosen != null && mounted) {
                              setState(() => dates = chosen);
                            }
                          },
                          icon: const Icon(Icons.date_range_outlined),
                          label: Text(dates == null
                              ? 'Filter by date'
                              : '${stamp(dates!.start).split(' ').first} – ${stamp(dates!.end).split(' ').first}')),
                      if (dates != null)
                        TextButton(
                            onPressed: () => setState(() => dates = null),
                            child: const Text('Clear dates')),
                    ]),
                  ]))),
          const SizedBox(height: 12),
          Text(
              '${filtered.length} ${widget.verificationOnly ? 'payments awaiting verification' : 'transactions'}'),
          if (filtered.isEmpty)
            const AgriEmptyState(
                title: 'No orders found.',
                message:
                    'New orders and matching transactions will appear here.',
                icon: Icons.shopping_bag_outlined),
          for (final order in filtered)
            Card(
                child: ListTile(
              contentPadding: const EdgeInsets.all(16),
              leading: Icon(order.paymentStatus == 'paid'
                  ? Icons.verified_outlined
                  : Icons.pending_actions),
              title: Text('${peso(order.total)} · ${order.customerName}'),
              subtitle: Text(
                  '${paymentLabel(order.paymentStatus)}\n${orderLabel(order.orderStatus)}\n${stamp(order.createdAt)}\nOrder ${order.id}'),
              isThreeLine: true,
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => OrderDetailsView(
                          repo: widget.repo,
                          orderId: order.id,
                          customer: widget.customer,
                          owner: widget.owner &&
                              (order.businessOwnerId == widget.repo.uid ||
                                  (order.paymentMethod == 'Cash' &&
                                      order.businessOwnerId.isEmpty))))),
            )),
        ]);
      });
}
