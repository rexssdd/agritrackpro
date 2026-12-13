import 'dart:async';

import 'package:agritrack_pro/models/entities.dart';
import 'package:agritrack_pro/services/store_repository.dart';
import 'package:agritrack_pro/views/owner/store_hours_view.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repository extends Fake implements StoreRepository {
  final hours = StreamController<DocumentSnapshot<Map<String, dynamic>>>();
  StoreHours? saved;

  @override
  Stream<DocumentSnapshot<Map<String, dynamic>>> watchStoreHours() =>
      hours.stream;

  @override
  Future<void> saveStoreHours(StoreHours hours) async {
    saved = hours;
  }
}

// ignore: subtype_of_sealed_class
class _HoursDocument extends Fake
    implements DocumentSnapshot<Map<String, dynamic>> {
  @override
  Map<String, dynamic> data() => {
        'weekly': {
          '0': {'open': '09:00', 'close': '17:00'},
        },
        'specialDates': {
          '2026-12-25': {'closed': true},
        },
      };
}

void main() {
  testWidgets('loads before saving and converts AM/PM times for Firestore',
      (tester) async {
    final repo = _Repository();
    addTearDown(repo.hours.close);
    await tester.binding.setSurfaceSize(const Size(800, 1500));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        ),
        home: Scaffold(body: StoreHoursView(repo: repo)),
      ),
    );

    final save = find.byType(FilledButton);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    repo.hours.add(_HoursDocument());
    await tester.pumpAndSettle();

    final opening = find.text('Opens 9:00 AM');
    expect(opening, findsOneWidget);
    expect(find.text('Closes 5:00 PM'), findsNWidgets(7));
    await tester.tap(opening);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '4');
    await tester.enterText(find.byType(TextField).last, '30');
    await tester.tap(find.text('PM'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Opens 4:30 PM'), findsOneWidget);

    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(repo.saved!.weekly['0']!['open'], '16:30');
  });
}
