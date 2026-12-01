import 'package:flutter/foundation.dart';

typedef PosPrintUserFeedbackCallback = void Function(
  String message, {
  bool isError,
});

/// Optional hook for POS UI to show toasts when background printing fails/succeeds.
class PosPrintUserFeedback {
  PosPrintUserFeedback._();

  static PosPrintUserFeedbackCallback? onMessage;

  static void notify(String message, {bool isError = false}) {
    final handler = onMessage;
    if (handler != null) {
      handler(message, isError: isError);
      return;
    }
    if (kDebugMode) {
      debugPrint(isError ? '[print] $message' : '[print] $message');
    }
  }
}