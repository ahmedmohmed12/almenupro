import 'dart:html' as html;

import '../models/cashier_shift_expense.dart';
import '../models/order.dart';
import '../utils/admin_deep_link.dart';
import 'admin_order_focus_service.dart';

bool get browserNotificationsSupported => html.Notification.supported;

Future<String> browserNotificationPermissionStatus() async {
  if (!browserNotificationsSupported) return 'unsupported';
  return html.Notification.permission ?? 'default';
}

Future<String> requestBrowserNotificationPermission() async {
  if (!browserNotificationsSupported) return 'unsupported';
  final result = await html.Notification.requestPermission();
  return result ?? html.Notification.permission ?? 'default';
}

Future<void> showNewOrderBrowserNotification(Order order) async {
  if (!browserNotificationsSupported) return;
  if (html.Notification.permission != 'granted') return;

  final invoice = order.invoiceNumber ?? order.id.substring(0, 6);
  final body = '${order.customerName}\n${order.phone}\n'
      '${order.totalPrice.toStringAsFixed(3)} د.ك';

  final notification = html.Notification(
    '🔔 طلب جديد #$invoice',
    body: body,
    icon: 'icons/Icon-192.png',
    tag: 'almenupro-order-${order.id}',
    dir: 'rtl',
    lang: 'ar',
  );
  notification.onClick.listen((_) {
    final ref = (order.invoiceNumber ?? order.id).trim();
    html.window.history.pushState(null, '', AdminDeepLink.orderPath(ref));
    AdminOrderFocusService.instance.requestOrder(ref);
  });
}

Future<void> showCashierExpenseBrowserNotification(CashierShiftExpense expense) async {
  if (!browserNotificationsSupported) return;
  if (html.Notification.permission != 'granted') return;

  final title =
      '💵 مصروف درج جديد — ${expense.amount.toStringAsFixed(3)} د.ك';
  final body = [
    if (expense.cashierName.isNotEmpty) expense.cashierName,
    cashierExpenseCategoryLabelAr(expense.categoryId),
    if (expense.note.isNotEmpty) expense.note,
  ].where((line) => line.trim().isNotEmpty).join('\n');

  final notification = html.Notification(
    title,
    body: body,
    icon: 'icons/Icon-192.png',
    tag: 'almenupro-cashier-expense-${expense.id}',
    dir: 'rtl',
    lang: 'ar',
  );
  notification.onClick.listen((_) {
    html.window.history.pushState(null, '', '/admin');
    html.window.location.reload();
  });
}
