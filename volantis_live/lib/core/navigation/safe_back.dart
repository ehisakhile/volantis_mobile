import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

extension SafeBack on BuildContext {
  /// Back, or home when a deep link opened this screen with nothing behind it.
  void popOrHome() => canPop() ? pop() : go('/home');
}
