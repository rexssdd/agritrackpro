import 'package:flutter/material.dart';
import '../../models/store_role.dart';
import '../../services/store_repository.dart';
import '../expenses/expenses_view.dart';
import '../cashier/receipts_view.dart';
import '../customer/customer_order_view.dart';
import '../orders/orders_view.dart';
import '../../widgets/confirm_dialog.dart';
import '../inventory/stock_history_view.dart';
import '../inventory/product_inventory_view.dart';
import '../cashier/cashier_view.dart';
import '../../app/theme.dart';
import '../staff/staff_dashboard_view.dart';
import '../customer/customer_dashboard_view.dart';
import '../payments/notifications_view.dart';

class RoleWorkspace extends StatefulWidget {
  const RoleWorkspace(
      {super.key,
      required this.repo,
      required this.role,
      this.inventoryAccess = false});
  final StoreRepository repo;
  final StoreRole role;
  final bool inventoryAccess;
  @override
  State<RoleWorkspace> createState() => _RoleWorkspaceState();
}

class _RoleWorkspaceState extends State<RoleWorkspace> {
  int selected = 0;
  late List<(String, IconData, Widget Function())> destinations;
  final Map<int, Widget> _pages = {};
  final Set<int> _visited = {0};

  void _select(int index) {
    if (selected == index) return;
    setState(() {
      selected = index;
      _visited.add(index);
    });
  }

  @override
  void initState() {
    super.initState();
    destinations = buildDestinations();
  }

  @override
  void didUpdateWidget(covariant RoleWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.role != widget.role ||
        oldWidget.inventoryAccess != widget.inventoryAccess ||
        oldWidget.repo != widget.repo) {
      destinations = buildDestinations();
      selected = 0;
      _pages.clear();
      _visited
        ..clear()
        ..add(0);
    }
  }

  List<(String, IconData, Widget Function())> buildDestinations() => [
        if (widget.role == StoreRole.staff)
          (
            'Home',
            Icons.home_outlined,
            () => StaffDashboardView(repo: widget.repo, onOpen: _select)
          ),
        if (widget.role.canSell) ...[
          ('Checkout', Icons.point_of_sale, () => SalesView(repo: widget.repo)),
          (
            'Receipts',
            Icons.receipt_long,
            () => ReceiptsView(repo: widget.repo)
          ),
          if (widget.role == StoreRole.cashier ||
              widget.role == StoreRole.staff)
            (
              'Orders',
              Icons.pending_actions,
              () => OrdersView(repo: widget.repo, customer: false)
            ),
        ],
        if (widget.role.canManageInventory ||
            widget.role == StoreRole.staff) ...[
          (
            'Inventory',
            Icons.inventory_2_outlined,
            () => InventoryView(
                repo: widget.repo,
                isOwner: false,
                canEditProducts:
                    widget.role.canEditProducts || widget.inventoryAccess,
                canAdjustStock:
                    widget.role.canManageInventory || widget.inventoryAccess)
          ),
          if (widget.role.canManageInventory || widget.inventoryAccess)
            (
              'Movements',
              Icons.history,
              () => StockHistoryView(repo: widget.repo)
            ),
        ],
        if (widget.role.canRecordExpenses)
          (
            'Expenses',
            Icons.payments_outlined,
            () => ExpensesView(repo: widget.repo, canRecord: true)
          ),
        if (widget.role == StoreRole.customer) ...[
          (
            'Home',
            Icons.home_outlined,
            () => CustomerDashboardView(
                repo: widget.repo,
                onShop: () => _select(1),
                onOrders: () => _select(2))
          ),
          (
            'Shop',
            Icons.storefront,
            () => CustomerOrderView(repo: widget.repo)
          ),
          (
            'Orders',
            Icons.receipt_long,
            () => OrdersView(repo: widget.repo, customer: true)
          ),
          (
            'Transactions',
            Icons.manage_search_outlined,
            () => OrdersView(repo: widget.repo, customer: true, history: true)
          ),
          (
            'Notifications',
            Icons.notifications_outlined,
            () => NotificationsView(repo: widget.repo)
          ),
        ],
      ];

  Widget _sidebar() => Material(
        color: Colors.white,
        child: SafeArea(
          child: ListView(padding: const EdgeInsets.all(12), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('AGRITRACK PRO',
                        style: TextStyle(
                            color: AgriTheme.darkGreen,
                            fontSize: 12,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('${widget.role.label} workspace',
                        style: const TextStyle(
                            fontSize: 19, fontWeight: FontWeight.w800)),
                  ]),
            ),
            for (var i = 0; i < destinations.length; i++)
              ListTile(
                leading: Icon(destinations[i].$2),
                title: Text(destinations[i].$1),
                selected: selected == i,
                selectedColor: AgriTheme.darkGreen,
                selectedTileColor: AgriTheme.paleGreen,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                onTap: () => _select(i),
              ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      appBar: AppBar(
          title:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('AgriTrack Pro',
                style: TextStyle(
                    fontWeight: FontWeight.w800, color: AgriTheme.darkGreen)),
            Text('${widget.role.label} • ${destinations[selected].$1}',
                style: Theme.of(context)
                    .textTheme
                    .labelMedium
                    ?.copyWith(color: AgriTheme.darkGreen)),
          ]),
          actions: [
            IconButton(
                tooltip: 'Sign out',
                onPressed: () async {
                  if (await confirmLogout(context)) {
                    await widget.repo.auth.signOut();
                  }
                },
                icon: const Icon(Icons.logout)),
          ]),
      body: Row(children: [
        if (wide) SizedBox(width: 250, child: _sidebar()),
        Expanded(
            child: Center(
                child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: SizedBox.expand(
              child: IndexedStack(
            key: ValueKey((widget.repo, widget.role, widget.inventoryAccess)),
            index: selected,
            children: [
              for (var i = 0; i < destinations.length; i++)
                _visited.contains(i)
                    ? _pages.putIfAbsent(i, destinations[i].$3)
                    : const SizedBox.shrink()
            ],
          )),
        ))),
      ]),
      bottomNavigationBar: wide
          ? null
          : widget.role == StoreRole.staff
              ? NavigationBar(
                  selectedIndex: switch (selected) {
                    0 => 0,
                    1 => 1,
                    4 => 2,
                    _ => 3
                  },
                  onDestinationSelected: (index) async {
                    if (index < 3) {
                      _select([0, 1, 4][index]);
                      return;
                    }
                    final target = await showModalBottomSheet<int>(
                      context: context,
                      showDragHandle: true,
                      builder: (context) => SafeArea(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                        ListTile(
                            leading: const Icon(Icons.receipt_long_outlined),
                            title: const Text('Sales history'),
                            onTap: () => Navigator.pop(context, 2)),
                        ListTile(
                            leading: const Icon(Icons.local_shipping_outlined),
                            title: const Text('Customer orders'),
                            onTap: () => Navigator.pop(context, 3)),
                        if (widget.inventoryAccess)
                          ListTile(
                              leading: const Icon(Icons.history),
                              title: const Text('Stock movements'),
                              onTap: () => Navigator.pop(context, 5)),
                      ])),
                    );
                    if (target != null && mounted) {
                      _select(target);
                    }
                  },
                  destinations: const [
                    NavigationDestination(
                        icon: Icon(Icons.home_outlined), label: 'Home'),
                    NavigationDestination(
                        icon: Icon(Icons.point_of_sale_outlined),
                        label: 'Sales'),
                    NavigationDestination(
                        icon: Icon(Icons.inventory_2_outlined),
                        label: 'Inventory'),
                    NavigationDestination(
                        icon: Icon(Icons.more_horiz), label: 'More'),
                  ],
                )
              : destinations.length < 2
                  ? null
                  : NavigationBar(
                      selectedIndex: selected,
                      onDestinationSelected: _select,
                      destinations: destinations
                          .map((d) => NavigationDestination(
                              icon: Icon(d.$2), label: d.$1))
                          .toList(),
                    ),
    );
  }
}
