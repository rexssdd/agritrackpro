import 'entities.dart';

/// Query both the current month and every day displayed in the weekly chart.
class DashboardPeriod {
  DashboardPeriod(DateTime now)
      : today = DateTime(now.year, now.month, now.day),
        monthStart = DateTime(now.year, now.month),
        monthEnd = DateTime(now.year, now.month + 1),
        weekStart = DateTime(now.year, now.month, now.day - 6);
  final DateTime today, monthStart, monthEnd, weekStart;
  DateTime get salesStart =>
      weekStart.isBefore(monthStart) ? weekStart : monthStart;
  bool inMonth(DateTime date) =>
      !date.isBefore(monthStart) && date.isBefore(monthEnd);
}

class DashboardSummary {
  DashboardSummary(
      {required this.period,
      required List<Sale> sales,
      required List<Expense> expenses,
      required List<Product> products}) {
    weeklySales = List.generate(
        7,
        (index) => (
              DateTime(period.today.year, period.today.month,
                  period.today.day - 6 + index),
              0.0
            ));
    for (final sale in sales) {
      if (period.inMonth(sale.createdAt)) {
        monthSales.add(sale);
        revenue += sale.total;
        cost += sale.cost;
      }
      final day = DateTime(
          sale.createdAt.year, sale.createdAt.month, sale.createdAt.day);
      if (day == period.today) todaySales += sale.total;
      for (var index = 0; index < weeklySales.length; index++) {
        if (weeklySales[index].$1 == day) {
          weeklySales[index] = (day, weeklySales[index].$2 + sale.total);
          break;
        }
      }
    }
    monthSales.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    spend = expenses
        .where((e) => period.inMonth(e.createdAt))
        .fold<double>(0, (sum, expense) => sum + expense.amount);
    activeProducts = products.where((p) => p.active).length;
    lowStock = products
        .where((p) => p.active && p.stock <= p.reorderLevel)
        .toList()
      ..sort((a, b) => a.stock.compareTo(b.stock));
  }
  final DashboardPeriod period;
  final monthSales = <Sale>[];
  late final List<(DateTime, double)> weeklySales;
  late final List<Product> lowStock;
  late final int activeProducts;
  double todaySales = 0, revenue = 0, cost = 0, spend = 0;
  bool get hasCompleteCosts => monthSales.every((sale) => sale.costRecorded);
  double get netProfit => revenue - cost - spend;
}
