import 'package:flutter/material.dart';
import '../../models/payment_models.dart';
import '../../services/store_repository.dart';
import '../../utils/formatters.dart';
import '../../widgets/agri_page.dart';
import '../../widgets/feedback.dart';
import '../orders/order_details_view.dart';

class NotificationsView extends StatefulWidget {
  const NotificationsView({super.key, required this.repo});
  final StoreRepository repo;
  @override
  State<NotificationsView> createState() => _NotificationsViewState();
}

class _NotificationsViewState extends State<NotificationsView> {
  late final notifications = widget.repo.watchPaymentNotifications();
  @override
  Widget build(BuildContext context) =>
      StreamBuilder<List<PaymentNotification>>(
          stream: notifications,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(child: Text('Unable to load notifications.'));
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            return ListView(padding: const EdgeInsets.all(20), children: [
              const AgriPageHeader(
                  title: 'Notifications',
                  subtitle:
                      'Payment decisions and order updates from your farm.',
                  icon: Icons.notifications_outlined),
              if (snapshot.data!.isEmpty)
                const AgriEmptyState(
                    title: 'No notifications yet',
                    message: 'Payment and order updates will appear here.'),
              for (final item in snapshot.data!)
                Card(
                    child: ListTile(
                  leading: Icon(item.read
                      ? Icons.notifications_none
                      : Icons.notifications_active),
                  title: Text(item.title,
                      style: TextStyle(
                          fontWeight:
                              item.read ? FontWeight.normal : FontWeight.bold)),
                  subtitle: Text('${item.message}\n${stamp(item.createdAt)}'),
                  isThreeLine: true,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    try {
                      await widget.repo.markNotificationRead(item.id);
                    } catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(paymentErrorText(error))));
                      }
                    }
                    if (context.mounted) {
                      await Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                              builder: (_) => OrderDetailsView(
                                  repo: widget.repo,
                                  orderId: item.orderId,
                                  customer: true)));
                    }
                  },
                )),
            ]);
          });
}
