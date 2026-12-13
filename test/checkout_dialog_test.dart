import 'dart:async';

import 'package:agritrack_pro/app/theme.dart';
import 'package:agritrack_pro/models/entities.dart';
import 'package:agritrack_pro/services/store_repository.dart';
import 'package:agritrack_pro/widgets/checkout_dialog.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class CheckoutRepository extends Fake implements StoreRepository {
  final requests = <String?>[];
  final hours = StreamController<DocumentSnapshot<Map<String, dynamic>>>();
  final payments = StreamController<DocumentSnapshot<Map<String, dynamic>>>();
  @override
  Stream<DocumentSnapshot<Map<String, dynamic>>> watchStoreHours() =>
      hours.stream;
  int sequence = 0;
  @override
  Stream<DocumentSnapshot<Map<String, dynamic>>> watchGcashSettings() =>
      payments.stream;
  @override
  String newRequestId() => 'request-${++sequence}';
  @override
  Future<String> createCustomerOrder(List<CartLine> cart,
      {required String deliveryMode,
      required String paymentMethod,
      String paymentReference = '',
      String address = '',
      String customerEmail = '',
      String customerName = '',
      String? requestId}) async {
    requests.add(requestId);
    if (requests.length == 1) {
      throw FirebaseFunctionsException(
          code: 'unavailable', message: 'Please retry');
    }
    return 'order-created';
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

// ignore: subtype_of_sealed_class
class _PaymentDocument extends Fake
    implements DocumentSnapshot<Map<String, dynamic>> {
  _PaymentDocument(this.settings);
  final Map<String, dynamic> settings;

  @override
  Map<String, dynamic> data() => settings;
}

void main() {
  testWidgets(
      'closed-store checkout shows the schedule and can submit a pending order',
      (tester) async {
    final repo = CheckoutRepository();
    addTearDown(repo.hours.close);
    addTearDown(repo.payments.close);
    String? result;
    final product = Product(
        id: 'rice',
        name: 'Rice',
        category: 'Seeds',
        unit: 'bag',
        price: 100,
        cost: 60,
        stock: 5,
        reorderLevel: 1);
    await tester.pumpWidget(MaterialApp(
        theme: AgriTheme.light,
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      result = await showDialog<String>(
                          context: context,
                          builder: (_) => CheckoutDialog(
                              repo: repo,
                              cart: [CartLine(product, 2)],
                              now: () => DateTime.utc(2026, 12, 11, 1)));
                    },
                    child: const Text('Open checkout'))))));
    await tester.tap(find.text('Open checkout'));
    await tester.pumpAndSettle();
    DropdownMenuItem<String> gcashOption() {
      final dropdown = tester.widget<DropdownButton<String>>(
          find.byWidgetPredicate((widget) =>
              widget is DropdownButton<String> && widget.value == 'Cash'));
      return dropdown.items!.singleWhere((item) => item.value == 'GCash');
    }

    expect(gcashOption().enabled, isFalse);
    repo.payments.add(_PaymentDocument({'enabled': true, 'ownerId': 'owner'}));
    await tester.pumpAndSettle();
    expect(gcashOption().enabled, isFalse);
    repo.payments.add(_PaymentDocument({
      'enabled': true,
      'ownerId': 'owner',
      'imageBase64': 'image',
      'accountName': 'Store',
      'mobileNumber': '09171234567',
    }));
    await tester.pumpAndSettle();
    expect(gcashOption().enabled, isTrue);
    repo.hours.add(_HoursDocument(false));
    await tester.pumpAndSettle();
    expect(find.text(StoreHours.closedOrderMessage), findsOneWidget);
    final placeOrder = find.widgetWithText(FilledButton, 'Place order');
    expect(tester.widget<FilledButton>(placeOrder).onPressed, isNotNull);
    expect(repo.requests, isEmpty);

    await tester.tap(find.text('Place order'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your name'), findsOneWidget);
    expect(repo.requests, isEmpty);
    await tester.enterText(find.byType(TextFormField).first, 'Farmer');
    await tester.tap(find.text('Place order'));
    await tester.pumpAndSettle();
    expect(find.text('Retry order'), findsOneWidget);
    expect(
        tester.widget<TextFormField>(find.byType(TextFormField).first).enabled,
        false);
    await tester.tap(find.text('Retry order'));
    await tester.pumpAndSettle();
    expect(repo.requests, ['request-1', 'request-1']);
    expect(result, 'order-created');
    expect(tester.takeException(), isNull);
  });
}
