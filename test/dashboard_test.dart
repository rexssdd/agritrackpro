import 'package:agritrack_pro/app/theme.dart';
import 'package:agritrack_pro/models/dashboard_summary.dart';
import 'package:agritrack_pro/models/entities.dart';
import 'package:agritrack_pro/services/store_repository.dart';
import 'package:agritrack_pro/views/owner/dashboard_view.dart';
import 'package:agritrack_pro/views/owner/owner_console.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Sale sampleSale(String id, DateTime date, double total, double cost) =>
    Sale(id, {
      'createdAt': Timestamp.fromDate(date),
      'total': total,
      'cost': cost,
      'method': 'Cash',
      'amountPaid': total,
      'items': [
        {
          'productId': 'seed',
          'name': 'Corn seeds',
          'quantity': 1,
          'price': total,
          'subtotal': total,
          'unit': 'bag'
        }
      ],
    });

Product sampleProduct({int stock = 3, bool active = true}) => Product(
    id: 'seed',
    name: 'Corn seeds',
    category: 'Seeds',
    unit: 'bag',
    price: 250,
    cost: 100,
    stock: stock,
    reorderLevel: 5,
    active: active);

class DashboardRepo extends Fake implements StoreRepository {
  bool fail = false;
  int productReads = 0;
  int orderReads = 0;
  @override
  Stream<List<CustomerOrder>> watchCustomerOrders() {
    orderReads++;
    return Stream.value([]);
  }

  @override
  Stream<List<Product>> watchProducts() {
    productReads++;
    return Stream.value([sampleProduct()]);
  }

  @override
  Stream<List<Sale>> watchSalesForPeriod(DateTime from, DateTime until) => fail
      ? Stream.error(StateError('offline'))
      : Stream.value([sampleSale('receipt-1', DateTime.now(), 250, 100)]);
  @override
  Stream<List<Expense>> watchExpensesForPeriod(DateTime from, DateTime until) =>
      Stream.value([]);
}

void main() {
  testWidgets('owner orders are reachable and do not load before opening',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = DashboardRepo();
    await tester.pumpWidget(
        MaterialApp(theme: AgriTheme.light, home: OwnerConsole(repo: repo)));
    await tester.pumpAndSettle();
    expect(repo.orderReads, 0);
    await tester.tap(find.text('Orders'));
    await tester.pumpAndSettle();
    expect(find.text('Customer preorders'), findsOneWidget);
    expect(repo.orderReads, 1);
    expect(tester.takeException(), isNull);
  });
  test(
      'weekly sales cross month and year boundaries without inflating month profit',
      () {
    final period = DashboardPeriod(DateTime(2026, 1, 2));
    expect(period.salesStart, DateTime(2025, 12, 27));
    final summary = DashboardSummary(period: period, products: [
      sampleProduct()
    ], sales: [
      sampleSale('prior', DateTime(2025, 12, 31), 900, 300),
      sampleSale('today', DateTime(2026, 1, 2), 250, 100)
    ], expenses: [
      Expense('rent', {
        'amount': 50,
        'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1))
      }),
      Expense('old', {
        'amount': 500,
        'createdAt': Timestamp.fromDate(DateTime(2025, 12, 31))
      })
    ]);
    expect(summary.weeklySales.fold<double>(0, (total, day) => total + day.$2),
        1150);
    expect(summary.todaySales, 250);
    expect(summary.netProfit, 100);
    expect(summary.monthSales.map((sale) => sale.id), ['today']);
  });

  test('archived stock is excluded and empty periods report zero totals', () {
    final summary = DashboardSummary(
        period: DashboardPeriod(DateTime(2026, 11, 29)),
        sales: [],
        expenses: [],
        products: [sampleProduct(active: false)]);
    expect(summary.activeProducts, 0);
    expect(summary.lowStock, isEmpty);
    expect(summary.netProfit, 0);
    expect(summary.weeklySales, hasLength(7));
  });

  for (final size in [const Size(360, 800), const Size(1280, 1000)]) {
    testWidgets('owner dashboard actions and receipts work at $size',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = DashboardRepo();
      int? opened;
      await tester.pumpWidget(MaterialApp(
          theme: AgriTheme.light,
          home: Scaffold(
              body: DashboardView(
                  repo: repo, onOpen: (index) => opened = index))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('New sale'));
      expect(opened, 2);
      await tester.scrollUntilVisible(find.text('Manage inventory'), 200,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Manage inventory'));
      expect(opened, 1);
      await tester.scrollUntilVisible(find.text('Recent transactions'), 250,
          scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('All receipts'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All receipts'));
      expect(opened, 7);
      await tester.scrollUntilVisible(
          find.byIcon(Icons.chevron_right).last, 250,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_right).last);
      await tester.pumpAndSettle();
      expect(find.text('Transaction summary'), findsOneWidget);
      expect(find.text('Receipt: receipt-1'), findsOneWidget);
      expect(repo.productReads, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('dashboard provides a working retry after a stream error',
      (tester) async {
    final repo = DashboardRepo()..fail = true;
    await tester.pumpWidget(MaterialApp(
        theme: AgriTheme.light,
        home: Scaffold(body: DashboardView(repo: repo))));
    await tester.pumpAndSettle();
    expect(find.text('Unable to load dashboard'), findsOneWidget);
    repo.fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Store overview'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
