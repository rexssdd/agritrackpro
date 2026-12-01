import 'package:flutter/material.dart';
import '../../services/store_repository.dart';
import '../cashier/receipts_view.dart';
import '../expenses/expenses_view.dart';
import '../inventory/product_inventory_view.dart';
import '../inventory/stock_history_view.dart';
import '../orders/orders_view.dart';
import '../owner/accounts_view.dart';
import '../owner/product_performance_view.dart';
import '../owner/reports_view.dart';

/// The administrator workspace is a read-only monitoring console with account
/// management kept in its own tab.
class AdminConsole extends StatelessWidget {
  const AdminConsole({super.key, required this.repo});
  final StoreRepository repo;

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 8,
        child: Scaffold(
          appBar: AppBar(
            title: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Administrator monitoring'),
                Text('Accounts, operations and project logs'),
              ],
            ),
            bottom: const TabBar(
              isScrollable: true,
              tabs: [
                Tab(
                    icon: Icon(Icons.manage_accounts_outlined),
                    text: 'Accounts'),
                Tab(
                    icon: Icon(Icons.inventory_2_outlined),
                    text: 'Products & costs'),
                Tab(icon: Icon(Icons.history), text: 'Stock in/out'),
                Tab(
                    icon: Icon(Icons.payments_outlined),
                    text: 'Buying & expenses'),
                Tab(icon: Icon(Icons.bar_chart), text: 'Sales & profit'),
                Tab(icon: Icon(Icons.receipt_long_outlined), text: 'Receipts'),
                Tab(
                    icon: Icon(Icons.stacked_bar_chart_outlined),
                    text: 'Trends'),
                Tab(icon: Icon(Icons.local_shipping_outlined), text: 'Orders'),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              AccountsView(repo: repo),
              InventoryView(
                repo: repo,
                isOwner: false,
                canEditProducts: false,
                canAdjustStock: false,
              ),
              StockHistoryView(repo: repo),
              ExpensesView(repo: repo, canRecord: false),
              ReportsView(repo: repo),
              ReceiptsView(repo: repo),
              ProductPerformanceView(repo: repo),
              OrdersView(repo: repo, customer: false),
            ],
          ),
        ),
      );
}
