import 'package:agritrack_pro/app/theme.dart';
import 'package:agritrack_pro/models/entities.dart';
import 'package:agritrack_pro/services/store_repository.dart';
import 'package:agritrack_pro/views/expenses/expenses_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class ExpenseRepo extends Fake implements StoreRepository {
  bool fail = true;
  String? description;
  double? amount;
  @override
  Stream<List<Expense>> watchExpenses() => Stream.value([]);
  @override
  Future<void> addExpense(String description, String category, double amount,
      {DateTime? expenseDate}) async {
    if (fail) throw StateError('offline');
    this.description = description;
    this.amount = amount;
  }
}

void main() {
  testWidgets(
      'expense form validates amounts and keeps fields after a failed save',
      (tester) async {
    final repo = ExpenseRepo();
    await tester.pumpWidget(MaterialApp(
        theme: AgriTheme.light,
        home: Scaffold(body: ExpensesView(repo: repo, canRecord: true))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record expense'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a description.'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Description'), '  Delivery fee  ');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount (₱)'), '-20');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter an amount greater than zero'),
        findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount (₱)'), '75.50');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unable to save expense'), findsOneWidget);
    expect(find.text('  Delivery fee  '), findsOneWidget);
    repo.fail = false;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(repo.description, 'Delivery fee');
    expect(repo.amount, 75.5);
    expect(find.text('Expense recorded.'), findsOneWidget);
  });
}
