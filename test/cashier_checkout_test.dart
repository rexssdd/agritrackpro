import 'dart:async';

import 'package:agritrack_pro/models/entities.dart';
import 'package:agritrack_pro/services/store_repository.dart';
import 'package:agritrack_pro/views/cashier/cashier_view.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class CheckoutRepo extends Fake implements StoreRepository {
  CheckoutRepo({this.hours});

  final Stream<DocumentSnapshot<Map<String, dynamic>>>? hours;
  final requests = <String?>[];
  bool failOnce = false;
  bool checkoutDenied = false;
  @override
  Stream<List<Product>> watchProducts() => Stream.value([
        Product(
            id: 'rice',
            name: 'Rice',
            category: 'Seeds',
            unit: 'bag',
            price: 100,
            cost: 0,
            stock: 5,
            reorderLevel: 1),
      ]);
  @override
  Stream<List<Sale>> watchReceipts() => Stream.value([]);
  @override
  Future<Sale> getReceipt(String id) async => Sale(id, {
        'total': 100,
        'amountPaid': 100,
        'method': 'Cash',
        'items': [
          {
            'name': 'Rice',
            'quantity': 1,
            'unit': 'bag',
            'price': 100,
            'subtotal': 100
          },
        ],
      });
  @override
  Stream<DocumentSnapshot<Map<String, dynamic>>> watchStoreHours() =>
      hours ?? Stream.value(_HoursDocument(true));
  @override
  String newRequestId() => 'checkout-request';
  @override
  Future<String> checkout(List<CartLine> cart,
      {required String method,
      required double amountPaid,
      required String customer,
      String paymentReference = '',
      bool paymentVerified = false,
      String? requestId}) async {
    requests.add(requestId);
    if (checkoutDenied) {
      throw FirebaseException(
          plugin: 'cloud_firestore', code: 'permission-denied');
    }
    if (failOnce) {
      failOnce = false;
      throw FirebaseException(
          plugin: 'cloud_firestore',
          code: 'unavailable',
          message: 'Connection lost');
    }
    return 'receipt-123';
  }
}

// ignore: subtype_of_sealed_class
class _HoursDocument extends Fake
    implements DocumentSnapshot<Map<String, dynamic>> {
  _HoursDocument(this.enabled);
  final bool enabled;

  @override
  Map<String, dynamic> data() => {'enabled': enabled};
}

void main() {
  Future<void> open(WidgetTester tester, CheckoutRepo repo,
      {DateTime Function()? clock}) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SalesView(
                repo: repo,
                now: clock ?? () => DateTime.utc(2026, 12, 11, 1)))));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byIcon(Icons.add_circle).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add_circle).first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Complete sale'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Complete sale'));
    await tester.pumpAndSettle();
  }

  testWidgets('floating cart counts units and jumps to payment',
      (tester) async {
    final repo = CheckoutRepo();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SalesView(
                repo: repo, now: () => DateTime.utc(2026, 12, 11, 1)))));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Go to payment'), findsNothing);
    final add = find.text('Add to cart').first;
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('Cart · 1 item'), findsOneWidget);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('Cart · 2 items'), findsOneWidget);

    final payment = find.text('Payment method');
    expect(payment.hitTestable(), findsNothing);
    await tester.tap(find.text('Cart · 2 items'));
    await tester.pumpAndSettle();
    expect(payment.hitTestable(), findsOneWidget);
    expect(repo.requests, isEmpty);
  });

  testWidgets('cashier sale is disabled at closing time or when paused',
      (tester) async {
    final hours = StreamController<DocumentSnapshot<Map<String, dynamic>>>();
    addTearDown(hours.close);
    final repo = CheckoutRepo(hours: hours.stream);
    var now = DateTime.utc(2026, 12, 11, 8, 59);
    hours.add(_HoursDocument(true));
    await open(tester, repo, clock: () => now);

    final closed = find.text('Store is closed');
    void expectDisabled() {
      final button = find.ancestor(
          of: closed,
          matching: find.byWidgetPredicate((w) => w is FilledButton));
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
    }

    now = DateTime.utc(2026, 12, 11, 9);
    await tester.pump(const Duration(minutes: 1));
    expectDisabled();
    expect(repo.requests, isEmpty);

    now = DateTime.utc(2026, 12, 12, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('Complete sale'), findsOneWidget);
    hours.add(_HoursDocument(false));
    await tester.pumpAndSettle();
    expectDisabled();
    expect(repo.requests, isEmpty);
  });

  testWidgets(
      'invalid payment amount leaves checkout editable without creating a request',
      (tester) async {
    final repo = CheckoutRepo();
    await open(tester, repo);
    await tester.tap(find.text('Complete sale'));
    await tester.pumpAndSettle();
    expect(repo.requests, isEmpty);
    expect(
        find.textContaining('Enter a valid amount received.'), findsOneWidget);
    expect(find.text('Retry transaction'), findsNothing);
    await tester.enterText(
        find.widgetWithText(TextField, 'Amount received (₱)'), '100');
    await tester.tap(find.text('Complete sale'));
    await tester.pumpAndSettle();
    expect(repo.requests, ['checkout-request']);
    expect(find.text('Transaction summary'), findsOneWidget);
    expect(find.text('Receipt: receipt-123'), findsOneWidget);
    expect(find.byTooltip('Go to payment'), findsNothing);
  });
  testWidgets('an amount below the total is rejected before checkout',
      (tester) async {
    final repo = CheckoutRepo();
    await open(tester, repo);
    final amount = find.byType(TextField).last;
    await tester.enterText(amount, '99.99');
    await tester.tap(find.text('Complete sale'));
    await tester.pumpAndSettle();
    expect(find.text('Amount received is insufficient.'), findsOneWidget);
    expect(repo.requests, isEmpty);
    expect(tester.widget<TextField>(amount).controller!.text, '99.99');
  });
  testWidgets('uncertain checkout retries with the same request ID',
      (tester) async {
    final repo = CheckoutRepo()..failOnce = true;
    await open(tester, repo);
    await tester.enterText(
        find.widgetWithText(TextField, 'Amount received (₱)'), '100');
    await tester.tap(find.text('Complete sale'));
    await tester.pumpAndSettle();
    expect(find.text('Retry transaction'), findsOneWidget);
    await tester.tap(find.text('Retry transaction'));
    await tester.pumpAndSettle();
    expect(repo.requests, ['checkout-request', 'checkout-request']);
    expect(find.text('Retry transaction'), findsNothing);
  });
  testWidgets('a rejected Firestore sale keeps the cart editable',
      (tester) async {
    final repo = CheckoutRepo()..checkoutDenied = true;
    await open(tester, repo);
    final amount = find.byType(TextField).last;
    await tester.enterText(amount, '100');
    await tester.tap(find.text('Complete sale'));
    await tester.pumpAndSettle();
    expect(find.textContaining('You do not have access to this action'),
        findsOneWidget);
    expect(find.text('Retry transaction'), findsNothing);
    expect(tester.widget<TextField>(amount).controller!.text, '100');
  });
}
