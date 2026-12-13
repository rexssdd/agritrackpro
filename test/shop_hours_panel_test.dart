import 'package:agritrack_pro/models/entities.dart';
import 'package:agritrack_pro/views/customer/shop_hours_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shop hours update at closing time using the Philippine clock',
      (tester) async {
    const hours = StoreHours(
      specialDates: {
        '2026-12-12': {'closed': true},
      },
    );
    var now = DateTime.utc(2026, 12, 11, 8, 59);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 290,
            child: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
              child: ShopHoursPanel(
                hours: Stream.value(hours),
                now: () => now,
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Open now'), findsOneWidget);
    expect(find.text('Closes at 5:00 PM Philippine time'), findsOneWidget);

    now = DateTime.utc(2026, 12, 11, 9);
    await tester.pump(const Duration(seconds: 30));
    expect(find.text('Closed now'), findsOneWidget);
    expect(find.text(StoreHours.closedOrderMessage), findsOneWidget);
    expect(find.textContaining('Reopens Sun, Dec 13'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unavailable hours do not show an open or closed status',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: ShopHoursPanel(hours: Stream.error(StateError('offline'))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Store hours unavailable'), findsOneWidget);
    expect(find.text('Open now'), findsNothing);
  });
}
