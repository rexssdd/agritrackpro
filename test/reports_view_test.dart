import 'dart:async';

import 'package:agritrack_pro/models/entities.dart';
import 'package:agritrack_pro/services/store_repository.dart';
import 'package:agritrack_pro/utils/formatters.dart';
import 'package:agritrack_pro/views/owner/reports_view.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _ReportsRepository extends Fake implements StoreRepository {
  @override
  String get role => 'owner';
  final changes = StreamController<void>.broadcast();
  final windows = <(DateTime, DateTime)>[];
  final transactions = [
    Sale('february', {
      'total': 400,
      'costRecorded': false,
      'createdAt': Timestamp.fromDate(DateTime.utc(2026, 1, 31, 17)),
    }),
    Sale('january', {
      'total': 250,
      'cost': 100,
      'createdAt': Timestamp.fromDate(DateTime.utc(2026, 1, 1)),
    }),
  ];

  @override
  Stream<List<Sale>> watchSalesForPeriod(DateTime from, DateTime until) async* {
    windows.add((from, until));
    List<Sale> withinPeriod() => transactions
        .where((sale) =>
            !sale.createdAt.isBefore(from) && sale.createdAt.isBefore(until))
        .toList();
    yield withinPeriod();
    yield* changes.stream.map((_) => withinPeriod());
  }

  @override
  Future<void> recordSaleCost(String saleId, int costCents) async {
    expect(saleId, 'february');
    final sale = transactions.first;
    transactions[0] = Sale(sale.id, {
      'total': sale.total,
      'cost': costCents / 100,
      'costRecorded': true,
      'costSource': 'owner_entry',
      'createdAt': Timestamp.fromDate(sale.createdAt),
    });
    changes.add(null);
  }

  @override
  Stream<List<Expense>> watchExpensesForPeriod(DateTime from, DateTime until) =>
      Stream.value([]);
}

void main() {
  testWidgets(
      'reports recalculate profit when the owner records a purchase cost',
      (tester) async {
    final repo = _ReportsRepository();
    addTearDown(repo.changes.close);
    await tester.binding.setSurfaceSize(const Size(980, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ReportsView(repo: repo, now: () => DateTime.utc(2026, 1, 31, 18)),
      ),
    ));
    await tester.pumpAndSettle();

    expect(repo.windows, [
      (DateTime.utc(2026, 1, 31, 16), DateTime.utc(2026, 2, 28, 16)),
      (DateTime.utc(2025, 12, 31, 16), DateTime.utc(2026, 1, 31, 16)),
    ]);
    expect(find.text(peso(400)), findsWidgets);
    expect(find.text(peso(150)), findsOneWidget);
    expect(find.text('Unavailable'), findsNWidgets(4));
    await tester.ensureVisible(find.text('Purchase costs'));
    await tester.tap(find.text('Purchase costs'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Record cost'));
    await tester.tap(find.text('Record cost'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Total purchase cost (₱)'),
        '125.50');
    await tester.tap(find.text('Save cost'));
    await tester.pumpAndSettle();
    expect(find.text('Unavailable'), findsNothing);
    expect(find.text(peso(125.50)), findsWidgets);
    expect(find.text(peso(274.50)), findsWidgets);

    await tester.ensureVisible(find.text('This month'));
    await tester.tap(find.text('This month'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('This year').last);
    await tester.pumpAndSettle();
    expect(repo.windows.sublist(2), [
      (DateTime.utc(2025, 12, 31, 16), DateTime.utc(2026, 12, 31, 16)),
      (DateTime.utc(2024, 12, 31, 16), DateTime.utc(2025, 12, 31, 16)),
    ]);
  });
}
