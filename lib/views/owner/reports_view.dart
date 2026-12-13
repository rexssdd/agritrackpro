import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import '../../models/entities.dart';
import '../../services/financial_report_pdf.dart';
import '../../services/payment_files.dart';
import '../../services/store_repository.dart';
import '../../utils/formatters.dart';
import '../../widgets/agri_page.dart';
import '../../widgets/agri_ui.dart';
import '../../widgets/feedback.dart';

class ReportsView extends StatefulWidget {
  final StoreRepository repo;
  final VoidCallback? onProductPerformance;
  final DateTime Function() now;
  const ReportsView({
    super.key,
    required this.repo,
    this.onProductPerformance,
    this.now = DateTime.now,
  });
  @override
  ReportsViewState createState() => ReportsViewState();
}

class ReportsViewState extends State<ReportsView> {
  String period = 'This month';
  late Stream<List<Sale>> _sales, _previousSales;
  late Stream<List<Expense>> _expenses, _previousExpenses;
  bool generating = false;
  List<Sale>? _currentSales, _priorSales;
  List<Expense>? _currentExpenses, _priorExpenses;
  late DateTime _start, _end;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  void _connect() {
    final local = StoreHours.philippineTime(widget.now());
    final year = local.year, month = local.month, day = local.day;
    final monday = day - local.weekday + 1;
    final (previous, start, end) = switch (period) {
      'Today' => (
          DateTime.utc(year, month, day - 1),
          DateTime.utc(year, month, day),
          DateTime.utc(year, month, day + 1)
        ),
      'This week' => (
          DateTime.utc(year, month, monday - 7),
          DateTime.utc(year, month, monday),
          DateTime.utc(year, month, monday + 7)
        ),
      'This year' => (
          DateTime.utc(year - 1),
          DateTime.utc(year),
          DateTime.utc(year + 1)
        ),
      _ => (
          DateTime.utc(year, month - 1),
          DateTime.utc(year, month),
          DateTime.utc(year, month + 1)
        ),
    };
    const offset = Duration(hours: 8);
    _start = start.subtract(offset);
    _end = end.subtract(offset);
    final previousStart = previous.subtract(offset);
    _currentSales = _priorSales = null;
    _currentExpenses = _priorExpenses = null;
    _sales = widget.repo.watchSalesForPeriod(_start, _end);
    _expenses = widget.repo.watchExpensesForPeriod(_start, _end);
    _previousSales = widget.repo.watchSalesForPeriod(previousStart, _start);
    _previousExpenses =
        widget.repo.watchExpensesForPeriod(previousStart, _start);
  }

  bool matches(DateTime d) => !d.isBefore(_start) && d.isBefore(_end);

  Future<Uint8List> _buildReport(List<Sale> sales, List<Expense> expenses) =>
      FinancialReportPdf.build(
          period: period,
          sales: sales,
          expenses: expenses,
          previousSales: _priorSales ?? const [],
          previousExpenses: _priorExpenses ?? const []);

  Future<void> _exportReport(
      List<Sale> sales, List<Expense> expenses, String action) async {
    setState(() => generating = true);
    final name = 'AgriTrackPro-${period.replaceAll(' ', '-')}-report';
    try {
      final bytes = await _buildReport(sales, expenses);
      if (action == 'print') {
        await Printing.layoutPdf(onLayout: (_) async => bytes, name: name);
      } else if (action == 'share') {
        await Printing.sharePdf(bytes: bytes, filename: '$name.pdf');
      } else {
        final saved = await PaymentFiles.savePdf(bytes, name);
        if (mounted && saved != null) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Financial report saved.')));
        }
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Unable to generate report: $error')));
      }
    } finally {
      if (mounted) setState(() => generating = false);
    }
  }

  Future<void> generateReport() async {
    if (generating) return;
    if (_currentSales == null || _currentExpenses == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Report data is still loading. Please try again.')));
      return;
    }
    await _exportReport(_currentSales!, _currentExpenses!, 'save');
  }

  Future<void> _editSaleCost(Sale sale) async {
    final form = GlobalKey<FormState>();
    final initial = sale.manualCost ? sale.cost.toStringAsFixed(2) : '';
    var entered = initial;
    var saving = false;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => PopScope(
          canPop: !saving,
          child: AlertDialog(
            scrollable: true,
            title: const Text('Record cost of goods'),
            content: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Receipt ${sale.id}'),
                  for (final item in sale.items.whereType<Map>())
                    Text('${item['quantity']} × ${item['name']}'),
                  const SizedBox(height: 12),
                  const Text(
                      'Enter the original purchase cost for all items sold in this transaction.'),
                  TextFormField(
                    initialValue: initial,
                    enabled: !saving,
                    decoration: const InputDecoration(
                        labelText: 'Total purchase cost (₱)'),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (value) => entered = value,
                    validator: (value) {
                      final input = value?.trim() ?? '';
                      if (!RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(input) ||
                          (double.tryParse(input) ?? double.infinity) >
                              1000000000) {
                        return 'Enter an amount from ₱0 to ₱1,000,000,000 with up to two decimals.';
                      }
                      return null;
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (!form.currentState!.validate()) return;
                        update(() => saving = true);
                        try {
                          await widget.repo.recordSaleCost(sale.id,
                              (double.parse(entered.trim()) * 100).round());
                          if (dialogContext.mounted)
                            Navigator.pop(dialogContext);
                        } catch (error) {
                          if (dialogContext.mounted) {
                            update(() => saving = false);
                            errorMessage(dialogContext, error);
                          }
                        }
                      },
                child: Text(saving ? 'Saving…' : 'Save cost'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Sale>>(
        stream: _sales,
        builder: (context, ss) => StreamBuilder<List<Expense>>(
          stream: _expenses,
          builder: (context, es) => StreamBuilder<List<Sale>>(
            stream: _previousSales,
            builder: (context, pss) => StreamBuilder<List<Expense>>(
              stream: _previousExpenses,
              builder: (context, pes) {
                final snapshots = [ss, es, pss, pes];
                if (snapshots.any((x) => x.hasError)) {
                  return const Center(
                      child: Text('Unable to load financial reports.'));
                }
                if (snapshots.any((x) =>
                    !x.hasData ||
                    x.connectionState == ConnectionState.waiting)) {
                  return const Center(child: CircularProgressIndicator());
                }
                final sales =
                    ss.data!.where((x) => matches(x.createdAt)).toList();
                final expenses =
                    es.data!.where((x) => matches(x.createdAt)).toList();
                final priorSales = pss.data!;
                final editableCosts = widget.repo.role == 'owner'
                    ? [...sales, ...priorSales]
                        .where((sale) => !sale.costRecorded || sale.manualCost)
                        .toList()
                    : const <Sale>[];
                final hasCosts = sales.every((sale) => sale.costRecorded);
                final priorHasCosts =
                    priorSales.every((sale) => sale.costRecorded);
                final priorExpenses = pes.data!;
                _currentSales = sales;
                _currentExpenses = expenses;
                _priorSales = priorSales;
                _priorExpenses = priorExpenses;
                final revenue = sales.fold<double>(0, (a, b) => a + b.total);
                final cogs = sales.fold<double>(0, (a, b) => a + b.cost);
                final spend = expenses.fold<double>(0, (a, b) => a + b.amount);
                final profit = revenue - cogs - spend;
                final priorRevenue =
                    priorSales.fold<double>(0, (a, b) => a + b.total);
                final priorCogs =
                    priorSales.fold<double>(0, (a, b) => a + b.cost);
                final priorSpend =
                    priorExpenses.fold<double>(0, (a, b) => a + b.amount);
                return ListView(padding: const EdgeInsets.all(16), children: [
                  const AgriPageHeader(
                      title: 'Sales & profit',
                      subtitle:
                          'Compare performance across days, weeks, months, or years.',
                      icon: Icons.bar_chart_outlined),
                  if (widget.onProductPerformance != null)
                    Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                            onPressed: widget.onProductPerformance,
                            icon: const Icon(Icons.stacked_bar_chart_outlined),
                            label: const Text('Market trends by product'))),
                  DropdownButtonFormField<String>(
                      initialValue: period,
                      decoration:
                          const InputDecoration(labelText: 'Report period'),
                      items: ['Today', 'This week', 'This month', 'This year']
                          .map(
                              (x) => DropdownMenuItem(value: x, child: Text(x)))
                          .toList(),
                      onChanged: (x) {
                        if (x != null && x != period) {
                          setState(() {
                            period = x;
                            _connect();
                          });
                        }
                      }),
                  const SizedBox(height: 12),
                  PopupMenuButton<String>(
                      enabled: !generating,
                      onSelected: (action) =>
                          _exportReport(sales, expenses, action),
                      itemBuilder: (_) => const [
                            PopupMenuItem(
                                value: 'save', child: Text('Save PDF report')),
                            PopupMenuItem(
                                value: 'print', child: Text('Print report')),
                            PopupMenuItem(
                                value: 'share', child: Text('Share report'))
                          ],
                      child: FilledButton.icon(
                          onPressed: null,
                          icon: generating
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.picture_as_pdf_outlined),
                          label: Text(generating
                              ? 'Generating report...'
                              : 'Generate report'))),
                  const SizedBox(height: 16),
                  _comparisonTable(context, [
                    ('Revenue', revenue, priorRevenue),
                    (
                      'Cost of goods',
                      hasCosts ? cogs : null,
                      priorHasCosts ? priorCogs : null
                    ),
                    ('Expenses', spend, priorSpend),
                    (
                      'Net profit',
                      hasCosts ? profit : null,
                      priorHasCosts
                          ? priorRevenue - priorCogs - priorSpend
                          : null
                    ),
                    (
                      'Transactions',
                      sales.length.toDouble(),
                      priorSales.length.toDouble()
                    )
                  ]),
                  const SizedBox(height: 16),
                  AgriResponsiveGrid(minItemWidth: 150, children: [
                    AgriMetricCard(
                        title: 'Revenue',
                        value: peso(revenue),
                        icon: Icons.payments),
                    AgriMetricCard(
                        title: 'Cost of goods',
                        value: hasCosts ? peso(cogs) : 'Unavailable',
                        icon: Icons.shopping_bag),
                    AgriMetricCard(
                        title: 'Expenses',
                        value: peso(spend),
                        icon: Icons.receipt_long),
                    AgriMetricCard(
                        title: 'Estimated net profit',
                        value: hasCosts ? peso(profit) : 'Unavailable',
                        icon: Icons.savings)
                  ]),
                  const SizedBox(height: 14),
                  Text('${sales.length} completed transactions',
                      style: Theme.of(context).textTheme.titleMedium),
                  if (editableCosts.isNotEmpty)
                    ExpansionTile(
                      title: const Text('Purchase costs'),
                      subtitle: Text(
                          '${editableCosts.where((sale) => !sale.costRecorded).length} sales need a cost'),
                      children: [
                        for (final sale in editableCosts)
                          ListTile(
                            title: Text(stamp(sale.createdAt)),
                            subtitle: Text('Receipt ${sale.id}'),
                            trailing: TextButton(
                              onPressed: () => _editSaleCost(sale),
                              child: Text(sale.manualCost
                                  ? 'Edit ${peso(sale.cost)}'
                                  : 'Record cost'),
                            ),
                          ),
                      ],
                    ),
                  if (!hasCosts)
                    const Text(
                        'Purchase costs are unavailable for some sales in this period.')
                  else
                    const Text(
                        'Figures are operational estimates based on recorded sales, product costs, and expenses.',
                        style: TextStyle(color: Colors.black54, fontSize: 12)),
                ]);
              },
            ),
          ),
        ),
      );

  Widget _comparisonTable(
          BuildContext context, List<(String, double?, double?)> rows) =>
      Card(
          child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Current period vs previous period',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Table(columnWidths: const {
                      0: FlexColumnWidth(2),
                      1: FlexColumnWidth(1.3),
                      2: FlexColumnWidth(1.3),
                      3: FlexColumnWidth(1)
                    }, children: [
                      const TableRow(children: [
                        Padding(
                            padding: EdgeInsets.all(6), child: Text('Metric')),
                        Padding(
                            padding: EdgeInsets.all(6), child: Text('Current')),
                        Padding(
                            padding: EdgeInsets.all(6),
                            child: Text('Previous')),
                        Padding(
                            padding: EdgeInsets.all(6), child: Text('Change'))
                      ]),
                      for (final row in rows)
                        TableRow(children: [
                          Padding(
                              padding: const EdgeInsets.all(6),
                              child: Text(row.$1)),
                          Padding(
                              padding: const EdgeInsets.all(6),
                              child: Text(_metric(row.$1, row.$2))),
                          Padding(
                              padding: const EdgeInsets.all(6),
                              child: Text(_metric(row.$1, row.$3))),
                          Padding(
                              padding: const EdgeInsets.all(6),
                              child: Text(_change(row.$2, row.$3)))
                        ])
                    ])
                  ])));
  String _metric(String name, double? value) {
    if (value == null) return 'Unavailable';
    return name == 'Transactions' ? value.toInt().toString() : peso(value);
  }

  String _change(double? current, double? previous) {
    if (current == null || previous == null) return '—';
    return previous == 0
        ? (current == 0 ? '—' : 'New')
        : '${((current - previous) / previous * 100).toStringAsFixed(1)}%';
  }
}
