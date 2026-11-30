import 'dart:async';
import 'package:agritrack_pro/widgets/feedback.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('unexpected errors never expose service or platform diagnostics', () {
    for (final error in <Object>[
      Exception('[cloud_firestore/internal] Firebase failed'),
      FirebaseException(
          plugin: 'cloud_firestore',
          code: 'internal',
          message: 'Firestore backend failure'),
      FirebaseFunctionsException(
          code: 'not-found',
          message: 'Firebase function endpoint not deployed'),
      FirebaseFunctionsException(
          code: 'invalid-argument',
          message: '[cloud_functions/internal] Firebase failure'),
      PlatformException(
          code: 'unknown', message: 'Internal Android stacktrace'),
      StateError('No Firebase App has been created'),
    ]) {
      expect(userErrorText(error), genericErrorMessage);
      expect(paymentErrorText(error), genericErrorMessage);
    }
  });

  test('connection and timeout messages are generic and actionable', () {
    expect(
        userErrorText(FirebaseFunctionsException(
            code: 'unavailable', message: 'Firebase unavailable')),
        'Unable to connect. Check your internet connection and try again.');
    expect(userErrorText(TimeoutException('Firestore timed out')),
        'The request took too long. Please try again.');
  });

  test('customer validation remains useful without technical details', () {
    expect(
        paymentErrorText(FirebaseFunctionsException(
            code: 'invalid-argument',
            message:
                'This GCash reference has already been submitted for another order')),
        'This GCash reference has already been submitted for another order');
    expect(userErrorText(StateError('Choose a PNG or JPEG image.')),
        'Choose a PNG or JPEG image.');
  });
}
