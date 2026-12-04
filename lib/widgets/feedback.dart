import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';

const genericErrorMessage = 'Something went wrong. Please try again.';

String _validationText(Object? message, String fallback) {
  if (message is! String ||
      message.trim().isEmpty ||
      message.length > 600 ||
      RegExp(r'firebase|firestore|cloud[_ -]?functions|https?://|exception|stacktrace|oauth|google-services|sha-1|\[[^\]]+\]',
              caseSensitive: false)
          .hasMatch(message)) {
    return fallback;
  }
  return message.trim();
}

/// Keep service names, error codes, and internal exception details out of the UI.
String userErrorText(Object error, {String fallback = genericErrorMessage}) {
  if (error is TimeoutException) {
    return 'The request took too long. Please try again.';
  }
  if (error is FirebaseException) {
    return switch (error.code) {
      'unavailable' ||
      'network-request-failed' =>
        'Unable to connect. Check your internet connection and try again.',
      'deadline-exceeded' => 'The request took too long. Please try again.',
      'permission-denied' =>
        'You do not have access to this action. Please contact the store owner.',
      'unauthenticated' ||
      'user-token-expired' ||
      'invalid-user-token' =>
        'Please sign in again to continue.',
      'resource-exhausted' ||
      'too-many-requests' =>
        'Too many requests. Please wait a moment and try again.',
      'invalid-argument' when error is FirebaseFunctionsException =>
        _validationText(error.message, fallback),
      _ => fallback,
    };
  }
  
  if (error is PlatformException) {
    return switch (error.code) {
      'photo_access_denied' ||
      'camera_access_denied' =>
        'Photo access is unavailable. Check the app permissions and try again.',
      'save-failed' => 'Unable to save this file. Please try again.',
      'save-busy' => 'Please finish saving the current file first.',
      _ => fallback,
    };
  }

  if (error is StateError) return _validationText(error.message, fallback);
  if (error is FormatException) return _validationText(error.message, fallback);
  return fallback;
}

String paymentErrorText(Object error) => userErrorText(error);
bool paymentNeedsRetry(Object error) =>
    error is FirebaseFunctionsException &&
    ['unavailable', 'internal', 'unknown', 'deadline-exceeded', 'aborted']
        .contains(error.code);

void errorMessage(BuildContext context, Object error) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(userErrorText(error)),
  ));
}
