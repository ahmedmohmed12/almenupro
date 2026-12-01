import '../models/cashier_shift_expense.dart';
import '../models/order.dart';

Future<String> requestBrowserNotificationPermission() async {
  return 'unsupported';
}

Future<String> browserNotificationPermissionStatus() async {
  return 'unsupported';
}

Future<void> showNewOrderBrowserNotification(Order order) async {}

Future<void> showCashierExpenseBrowserNotification(CashierShiftExpense expense) async {}

bool get browserNotificationsSupported => false;
