import 'package:flutter/material.dart';
import '../../widgets/product_card.dart';
import 'package:intl/intl.dart';
import '../../app/theme.dart';
import '../../models/dashboard_summary.dart';
import '../../models/entities.dart';
import '../../models/product_performance_model.dart';
import '../../services/store_repository.dart';
import '../../widgets/agri_page.dart';
import '../../widgets/agri_ui.dart';
import '../../utils/formatters.dart';
import '../cashier/receipts_view.dart';

class DashboardView extends StatefulWidget {
  const DashboardView({super.key, required this.repo, this.onOpen});
  final StoreRepository repo;
  final ValueChanged<int>? onOpen;
  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  late DashboardPeriod _period;
  late Stream<List<Sale>> _sales;
  late Stream<List<Product>> _products;
  late Stream<List<Expense>> _expenses;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  @override
  void didUpdateWidget(covariant DashboardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repo != widget.repo) _connect();
  }

  void _connect() {
    _period = DashboardPeriod(DateTime.now());
    _sales =
        widget.repo.watchSalesForPeriod(_period.salesStart, _period.monthEnd);
    _products = widget.repo.watchProducts();
    _expenses = widget.repo
        .watchExpensesForPeriod(_period.monthStart, _period.monthEnd);
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Sale>>(
        stream: _sales,
        builder: (context, sales) => StreamBuilder<List<Product>>(
          stream: _products,
          builder: (context, products) => StreamBuilder<List<Expense>>(
            stream: _expenses,
            builder: (context, expenses) {
              if (sales.hasError || products.hasError || expenses.hasError) {
                return Center(
                    child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: AgriEmptyState(
                            title: 'Unable to load dashboard',
                            message: 'Check your connection and try again.',
                            icon: Icons.wifi_off_outlined,
                            action: OutlinedButton.icon(
                                onPressed: () => setState(_connect),
                                icon: const Icon(Icons.refresh),
                                label: const Text('Retry')))));
              }
              if (!sales.hasData || !products.hasData || !expenses.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final summary = DashboardSummary(
                  period: _period,
                  sales: sales.data!,
                  expenses: expenses.data!,
                  products: products.data!);
              final report = ProductPerformanceReport.fromRecords(
                  products.data!, summary.monthSales);
              return ListView(padding: const EdgeInsets.all(20), children: [
                AgriPageHeader(
                    title: 'Store overview',
                    subtitle:
                        DateFormat('EEEE, MMMM d, yyyy').format(_period.today),
                    icon: Icons.space_dashboard_outlined,
                    action: FilledButton.icon(
                        onPressed: widget.onOpen == null
                            ? null
                            : () => widget.onOpen!(2),
                        icon: const Icon(Icons.add),
                        label: const Text('New sale'))),
                const AgriHero(
                    title: 'Good day, Owner!',
                    subtitle:
                        'A clear view of your sales, stock, and store performance.',
                    compact: true,
                    icon: Icons.storefront_outlined),
                const SizedBox(height: 20),
                AgriResponsiveGrid(minItemWidth: 150, children: [
                  AgriMetricCard(
                      title: "Today's sales",
                      value: peso(summary.todaySales),
                      icon: Icons.payments_outlined),
                  AgriMetricCard(
                      title: 'Active products',
                      value: '${summary.activeProducts}',
                      icon: Icons.inventory_2_outlined,
                      color: const Color(0xFF1963A5),
                      background: const Color(0xFFEAF3FC)),
                  AgriMetricCard(
                      title: 'Month expenses',
                      value: peso(summary.spend),
                      icon: Icons.receipt_long_outlined,
                      color: const Color(0xFFA56700),
                      background: const Color(0xFFFFF6E5)),
                  AgriMetricCard(
                      title: 'Month net profit',
                      value: summary.hasCompleteCosts
                          ? peso(summary.netProfit)
                          : 'Unavailable',
                      icon: Icons.account_balance_wallet_outlined,
                      color: !summary.hasCompleteCosts
                          ? Colors.blueGrey
                          : summary.netProfit < 0
                              ? AgriTheme.error
                              : AgriTheme.darkGreen,
                      background: !summary.hasCompleteCosts
                          ? const Color(0xFFF1F3F5)
                          : summary.netProfit < 0
                              ? const Color(0xFFFFEEEE)
                              : AgriTheme.paleGreen),
                ]),
                const AgriSectionTitle('Quick actions'),
                AgriResponsiveGrid(
                    minItemWidth: 155,
                    itemHeight: 140,
                    children: [
                      for (final action in [
                        ('Manage inventory', Icons.inventory_2_outlined, 1),
                        ('View reports', Icons.bar_chart_outlined, 4),
                        ('Market trends', Icons.trending_up, 9),
                        ('Manage accounts', Icons.people_outline, 3),
                      ])
                        AgriQuickAction(
                            label: action.$1,
                            icon: action.$2,
                            onTap: widget.onOpen == null
                                ? null
                                : () => widget.onOpen!(action.$3)),
                    ]),
                const SizedBox(height: 20),
                LayoutBuilder(builder: (context, constraints) {
                  final chart = _salesChart(summary);
                  final tracker = _productTracker(report);
                  return constraints.maxWidth >= 820
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                              Expanded(flex: 3, child: chart),
                              const SizedBox(width: 16),
                              Expanded(flex: 2, child: tracker)
                            ])
                      : Column(children: [
                          chart,
                          const SizedBox(height: 12),
                          tracker
                        ]);
                }),
                AgriSectionTitle('Stock needs attention',
                    action: TextButton(
                        onPressed: widget.onOpen == null
                            ? null
                            : () => widget.onOpen!(1),
                        child: Text(
                            'View inventory (${summary.lowStock.length})'))),
                if (summary.lowStock.isEmpty)
                  const AgriEmptyState(
                      title: 'Stock levels look good',
                      message:
                          'All active products are above their reorder level.',
                      icon: Icons.task_alt)
                else
                  ...summary.lowStock.take(5).map((product) => Card(
                      child: InkWell(
                          onTap: widget.onOpen == null
                              ? null
                              : () => widget.onOpen!(1),
                          child: ProductSummary(
                              product: product,
                              subtitle:
                                  '${product.stock} ${product.unit} left\nReorder at ${product.reorderLevel} ${product.unit}')))),
                AgriSectionTitle('Recent transactions',
                    action: TextButton(
                        onPressed: widget.onOpen == null
                            ? null
                            : () => widget.onOpen!(7),
                        child: const Text('All receipts'))),
                if (summary.monthSales.isEmpty)
                  const AgriEmptyState(
                      title: 'No transactions this month',
                      message: 'Completed sales will appear here.',
                      icon: Icons.receipt_long_outlined)
                else
                  ...summary.monthSales.take(5).map((sale) => Card(
                      child: ListTile(
                          leading: const CircleAvatar(
                              backgroundColor: AgriTheme.paleGreen,
                              child: Icon(Icons.receipt_long_outlined,
                                  color: AgriTheme.darkGreen)),
                          title: Text(peso(sale.total),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle:
                              Text('${stamp(sale.createdAt)} · ${sale.method}'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => showReceipt(context, sale)))),
                const SizedBox(height: 20),
              ]);
            },
          ),
        ),
      );

  Widget _salesChart(DashboardSummary summary) {
    final largest = summary.weeklySales
        .fold<double>(1, (value, day) => day.$2 > value ? day.$2 : value);
    final total =
        summary.weeklySales.fold<double>(0, (sum, day) => sum + day.$2);
    return AgriPanel(
        title: 'Sales performance',
        subtitle: 'Last 7 days · ${peso(total)}',
        child: Column(children: [
          SizedBox(
              height: 174,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (final day in summary.weeklySales)
                  Expanded(
                      child: Semantics(
                          label:
                              '${DateFormat('MMMM d').format(day.$1)}: ${peso(day.$2)}',
                          child: Tooltip(
                              message:
                                  '${DateFormat('MMM d').format(day.$1)}: ${peso(day.$2)}',
                              child: Column(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Container(
                                        height: 6 + 126 * day.$2 / largest,
                                        width: 28,
                                        decoration: BoxDecoration(
                                            color: day.$1 == _period.today
                                                ? AgriTheme.darkGreen
                                                : const Color(0xFF91CBA4),
                                            borderRadius:
                                                BorderRadius.circular(7))),
                                    const SizedBox(height: 12),
                                    Text(DateFormat('E').format(day.$1),
                                        style: const TextStyle(
                                            fontSize: 11,
                                            color: AgriTheme.muted)),
                                  ])))),
              ])),
          if (total == 0)
            const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('Your next sale will start this chart.',
                    style: TextStyle(color: AgriTheme.muted))),
        ]));
  }

  Widget _productTracker(ProductPerformanceReport report) => AgriPanel(
      title: 'Product sales tracker',
      subtitle: 'This month',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (report.topSellers.isEmpty)
          const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('No product sales this month yet',
                  style: TextStyle(color: AgriTheme.muted)))
        else ...[
          const Text('BEST SELLER',
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                  color: AgriTheme.darkGreen)),
          const SizedBox(height: 8),
          Text(report.topSellers.first.name,
              style: Theme.of(context).textTheme.titleLarge),
          Text('${report.topSellers.first.unitsSold} sold this month',
              style: const TextStyle(color: AgriTheme.muted)),
          if (report.leastSellers.length > 1) ...[
            const Divider(height: 28),
            Text('Least selling: ${report.leastSellers.first.name}'),
          ],
        ],
        const SizedBox(height: 16),
        OutlinedButton.icon(
            onPressed: widget.onOpen == null ? null : () => widget.onOpen!(9),
            icon: const Icon(Icons.insights_outlined),
            label: const Text('See trends')),
      ]));
}
