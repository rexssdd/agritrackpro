import 'dart:async';

import 'package:agritrack_pro/app/theme.dart';
import 'package:agritrack_pro/models/entities.dart';
import 'package:agritrack_pro/services/store_repository.dart';
import 'package:agritrack_pro/views/customer/customer_dashboard_view.dart';
import 'package:agritrack_pro/views/orders/orders_view.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Firestore marks its interfaces sealed; these test doubles never reach the SDK.
// ignore: subtype_of_sealed_class
class OrderDocument extends Fake
    implements QueryDocumentSnapshot<Map<String, dynamic>> {
  OrderDocument(this.id, this.fields);
  @override
  final String id;
  final Map<String, dynamic> fields;
  @override
  Map<String, dynamic> data() => fields;
}

class OrderSnapshot extends Fake
    implements QuerySnapshot<Map<String, dynamic>> {
  OrderSnapshot(this.docs);
  @override
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
}

// ignore: subtype_of_sealed_class
class OrdersCollection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  final changes = StreamController<QuerySnapshot<Map<String, dynamic>>>();
  final filters = <Object?, Object?>{};

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #where) {
      filters[invocation.positionalArguments.single] =
          invocation.namedArguments[#isEqualTo];
      return this;
    }
    // An orderBy call would restore the composite index dependency.
    return super.noSuchMethod(invocation);
  }

  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) =>
      changes.stream;
}

class OrderDatabase extends Fake implements FirebaseFirestore {
  final orders = OrdersCollection();
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) {
    expect(path, 'customer_orders');
    return orders;
  }
}

class CustomerUser extends Fake implements User {
  @override
  String get uid => 'customer-1';
}

class CustomerAuth extends Fake implements FirebaseAuth {
  @override
  User get currentUser => CustomerUser();
}

class RecoveringOrdersRepo extends Fake implements StoreRepository {
  int reads = 0;
  @override
  Stream<List<Product>> watchProducts() => Stream.value([]);
  @override
  Stream<List<CustomerOrder>> watchCustomerOrders() => ++reads == 1
      ? Stream.error(StateError('internal database error'))
      : Stream.value([
          CustomerOrder('recovered-order', {'total': 100})
        ]);
}

void main() {
  test(
      'customer orders use an ownership filter and sort live snapshots locally',
      () async {
    final database = OrderDatabase();
    final repo =
        StoreRepository(firestore: database, authentication: CustomerAuth())
          ..role = 'customer';
    final updates = StreamIterator(repo.watchCustomerOrders());
    expect(database.orders.filters, {'customerId': 'customer-1'});
    final old = OrderDocument('old', {
      'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1)),
    });
    final recent = OrderDocument('recent', {
      'createdAt': Timestamp.fromDate(DateTime(2026, 2, 1)),
    });
    final legacy = OrderDocument('legacy', {});
    database.orders.changes.add(OrderSnapshot([old, legacy, recent]));
    expect(await updates.moveNext(), isTrue);
    expect(
        updates.current.map((order) => order.id), ['recent', 'old', 'legacy']);
    database.orders.changes.add(OrderSnapshot([old, legacy]));
    expect(await updates.moveNext(), isTrue);
    expect(updates.current.map((order) => order.id), ['old', 'legacy']);
    await updates.cancel();
    await database.orders.changes.close();
  });

  test('owner order history retains access to all orders', () async {
    final database = OrderDatabase();
    final repo =
        StoreRepository(firestore: database, authentication: CustomerAuth())
          ..role = 'owner';
    final next = repo.watchCustomerOrders().first;
    expect(database.orders.filters, isEmpty);
    database.orders.changes.add(OrderSnapshot([]));
    expect(await next, isEmpty);
    await database.orders.changes.close();
  });

  testWidgets('orders recover after Retry without exposing technical errors',
      (tester) async {
    final repo = RecoveringOrdersRepo();
    await tester.pumpWidget(MaterialApp(
        theme: AgriTheme.light,
        home: Scaffold(body: OrdersView(repo: repo, customer: true))));
    await tester.pumpAndSettle();
    expect(find.text('Unable to load orders'), findsOneWidget);
    expect(find.textContaining('internal database'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(repo.reads, 2);
    expect(find.textContaining('recovered-order'), findsOneWidget);
    expect(find.text('Unable to load orders'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('customer home recent orders recover after Retry',
      (tester) async {
    final repo = RecoveringOrdersRepo();
    await tester.pumpWidget(MaterialApp(
        theme: AgriTheme.light,
        home: Scaffold(
            body: CustomerDashboardView(
                repo: repo, onShop: () {}, onOrders: () {}))));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(repo.reads, 2);
    expect(find.text('View all orders'), findsOneWidget);
    expect(find.text('Unable to load orders'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
