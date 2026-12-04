import 'package:flutter/material.dart';
import '../../services/store_repository.dart';
import '../../services/demo_seeder.dart';
import 'accounts_view.dart';
import 'dashboard_view.dart';
import '../expenses/expenses_view.dart';
import '../inventory/product_inventory_view.dart';
import 'reports_view.dart';
import 'product_performance_view.dart';
import '../cashier/cashier_view.dart';
import '../inventory/stock_history_view.dart';
import '../cashier/receipts_view.dart';
import 'gcash_settings_view.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/feedback.dart';
import '../../app/theme.dart';
import '../orders/orders_view.dart';
import 'store_hours_view.dart';

/// Only mounted after the live profile confirms an active owner role.
class OwnerConsole extends StatefulWidget {
  const OwnerConsole({super.key, required this.repo});
  final StoreRepository repo;
  @override
  State<OwnerConsole> createState() => _OwnerConsoleState();
}

class _OwnerConsoleState extends State<OwnerConsole> {
  int selected = 0;
  bool seeding = false;
  bool publishing = false;
  final Set<int> _visited = {0};
  final Map<int, Widget> _pages = {};

  @override
  void didUpdateWidget(covariant OwnerConsole oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repo != widget.repo) {
      selected = 0;
      _visited
        ..clear()
        ..add(0);
      _pages.clear();
    }
  }

  void _select(int index) {
    if (selected == index) return;
    setState(() {
      selected = index;
      _visited.add(index);
    });
  }

  Future<void> publish() async {
    setState(() => publishing = true);
    try {
      await widget.repo.publishExistingData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('Existing catalog and receipts are ready for staff.')));
      }
    } catch (error) {
      if (mounted) {
        errorMessage(context, error);
      }
    } finally {
      if (mounted) setState(() => publishing = false);
    }
  }

  Future<void> seedDemo() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add sample store data?'),
        content: const Text(
            'Adds 8 sample products with illustrated images and 5 sample expenses to Firebase. These affect inventory and profit reports. Existing seed records are skipped.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Seed Firebase')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => seeding = true);
    try {
      final count = await DemoSeeder.seed(widget.repo);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Added $count sample records to Firebase.')));
      }
    } catch (error) {
      if (mounted) {
        errorMessage(context, error);
      }
    } finally {
      if (mounted) setState(() => seeding = false);
    }
  }

  static const labels = [
    'Overview',
    'Products',
    'Sales',
    'Accounts',
    'Reports',
    'Expenses',
    'Stock history',
    'Receipts',
    'GCash QR',
    'Market trends',
    'Orders',
    'Verify payments',
    'Transactions',
    'Store hours',
  ];
  static const icons = [
    Icons.dashboard_outlined,
    Icons.inventory_2_outlined,
    Icons.point_of_sale_outlined,
    Icons.manage_accounts_outlined,
    Icons.bar_chart,
    Icons.receipt_long_outlined,
    Icons.history,
    Icons.receipt_long,
    Icons.qr_code_2,
    Icons.stacked_bar_chart_outlined,
    Icons.local_shipping_outlined,
    Icons.fact_check_outlined,
    Icons.manage_search_outlined,
    Icons.schedule,
  ];
  Widget _page(int index) => switch (index) {
        0 => DashboardView(repo: widget.repo, onOpen: _select),
        1 => InventoryView(repo: widget.repo, isOwner: true),
        2 => SalesView(repo: widget.repo),
        3 => AccountsView(repo: widget.repo),
        4 => ReportsView(
            repo: widget.repo, onProductPerformance: () => _select(9)),
        5 => ExpensesView(repo: widget.repo, canRecord: true),
        6 => StockHistoryView(repo: widget.repo),
        7 => ReceiptsView(repo: widget.repo),
        8 => GcashSettingsView(repo: widget.repo),
        9 => ProductPerformanceView(repo: widget.repo),
        11 => OrdersView(
            repo: widget.repo,
            customer: false,
            owner: true,
            verificationOnly: true),
        12 => OrdersView(
            repo: widget.repo, customer: false, owner: true, history: true),
        13 => StoreHoursView(repo: widget.repo),
        _ => OrdersView(repo: widget.repo, customer: false, owner: true),
      };

  Widget _navigationTile(int index, {bool closeDrawer = false}) => ListTile(
        leading: Icon(icons[index]),
        title: Text(labels[index]),
        selected: selected == index,
        selectedColor: AgriTheme.darkGreen,
        selectedTileColor: AgriTheme.paleGreen,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        onTap: () {
          if (closeDrawer) Navigator.pop(context);
          _select(index);
        },
      );

  Widget _navigationList({bool closeDrawer = false}) => ListView(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 20),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 4, 12, 18),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('AGRITRACK PRO',
                  style: TextStyle(
                      color: AgriTheme.darkGreen,
                      fontSize: 12,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w800)),
              SizedBox(height: 4),
              Text('Owner workspace',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ]),
          ),
          for (final index in [0, 1, 2, 3, 4])
            _navigationTile(index, closeDrawer: closeDrawer),
          const Divider(height: 28),
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Text('MORE TOOLS',
                style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w700,
                    color: Colors.black54)),
          ),
          for (final index in [5, 6, 7, 8, 9, 10, 11, 12, 13])
            _navigationTile(index, closeDrawer: closeDrawer),
        ],
      );

  int get _bottomIndex => switch (selected) {
        0 => 0,
        2 || 7 || 10 || 11 || 12 => 1,
        1 || 6 => 2,
        4 || 5 || 9 => 3,
        3 || 8 => 4,
        _ => 0,
      };

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('AgriTrack Pro',
              style: TextStyle(
                  fontWeight: FontWeight.w800, color: AgriTheme.darkGreen)),
          Text(labels[selected],
              style: Theme.of(context)
                  .textTheme
                  .labelMedium
                  ?.copyWith(color: AgriTheme.darkGreen)),
        ]),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Owner actions',
            onSelected: (action) {
              if (action == 'accounts') _select(3);
              if (action == 'publish') publish();
              if (action == 'seed') seedDemo();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                  value: 'accounts',
                  child: ListTile(
                      leading: Icon(Icons.manage_accounts),
                      title: Text('Manage accounts'))),
              PopupMenuItem(
                  value: 'publish',
                  enabled: !publishing,
                  child: const ListTile(
                      leading: Icon(Icons.sync),
                      title: Text('Publish existing data'))),
              PopupMenuItem(
                  value: 'seed',
                  enabled: !seeding,
                  child: const ListTile(
                      leading: Icon(Icons.cloud_upload_outlined),
                      title: Text('Seed sample data'))),
            ],
          ),
          IconButton(
              tooltip: 'Sign out',
              onPressed: () async {
                if (await confirmLogout(context)) {
                  await widget.repo.auth.signOut();
                }
              },
              icon: const Icon(Icons.logout)),
        ],
      ),
      drawer: wide
          ? null
          : Drawer(child: SafeArea(child: _navigationList(closeDrawer: true))),
      body: Row(children: [
        if (wide)
          SizedBox(
              width: 250,
              child: Material(
                  color: Colors.white,
                  child: SafeArea(child: _navigationList()))),
        Expanded(
            child: Center(
                child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: SizedBox.expand(
              child: IndexedStack(
            key: ObjectKey(widget.repo),
            index: selected,
            children: [
              for (var i = 0; i < labels.length; i++)
                _visited.contains(i)
                    ? _pages.putIfAbsent(i, () => _page(i))
                    : const SizedBox.shrink()
            ],
          )),
        ))),
      ]),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _bottomIndex,
              onDestinationSelected: (value) =>
                  _select(const [0, 2, 1, 4, 3][value]),
              destinations: const [
                NavigationDestination(
                    icon: Icon(Icons.home_outlined), label: 'Home'),
                NavigationDestination(
                    icon: Icon(Icons.point_of_sale_outlined), label: 'Sales'),
                NavigationDestination(
                    icon: Icon(Icons.inventory_2_outlined), label: 'Inventory'),
                NavigationDestination(
                    icon: Icon(Icons.bar_chart_outlined), label: 'Reports'),
                NavigationDestination(
                    icon: Icon(Icons.people_outline), label: 'Users'),
              ],
            ),
    );
  }
}
