import '../models/order.dart';

import 'order_channel_utils.dart' show isWamdPaymentMethod;
import 'order_payments.dart' show orderPaymentLines, shiftPaymentBreakdown;
import 'pos_pending_orders.dart'
    show isPendingPosPickupOrder, pendingPosPickupOrders;

/// POS pickup orders can be held unpaid until the customer pays at pickup.
class OrderPaymentStatus {
  const OrderPaymentStatus._(this.storageValue);

  final String storageValue;

  static const pending = OrderPaymentStatus._('pending_payment');
  static const paid = OrderPaymentStatus._('paid');

  static OrderPaymentStatus? normalize(String? raw) {
    final value = (raw ?? '').trim().toLowerCase().replaceAll('-', '_');
    if (value.isEmpty) return null;
    if (value == 'pending_payment' ||
        value == 'pendingpayment' ||
        value == 'unpaid') {
      return pending;
    }
    if (value == 'paid') return paid;
    return null;
  }
}

bool isPendingPickupPayment(Order order) {
  // Kept for shift revenue + legacy callers; prefer pos_pending_orders.dart.
  return isPendingPosPickupOrder(order);
}

String? normalizeWamdStatus(Order order) {
  return order.wamdStatus?.trim().toLowerCase();
}

bool orderUsesWamdPayment(Order order) {
  final lines = orderPaymentLines(order);
  if (lines.any((line) => line.isWamd && line.amount > 0)) return true;
  return isWamdPaymentMethod(order.paymentMethod);
}

bool isWamdExcludedFromShiftRevenue(Order order) {
  final status = (normalizeWamdStatus(order) ?? '').trim().toLowerCase();
  if (status == 'pending' || status == 'rejected') return true;
  if (status.isEmpty && orderUsesWamdPayment(order)) return true;
  return false;
}

bool isWamdPendingForShift(Order order) {
  if (order.status == OrderStatus.cancelled) return false;
  final status = (normalizeWamdStatus(order) ?? '').trim().toLowerCase();
  if (status == 'pending') return true;
  if (status.isEmpty && orderUsesWamdPayment(order)) return true;
  return false;
}

double wamdAmountOfOrder(Order order) {
  final split = shiftPaymentBreakdown(order);
  if (split.wamd > 0) return split.wamd;
  if (orderUsesWamdPayment(order)) return order.totalPrice;
  return 0;
}

/// Unpaid held pickup orders still open at the counter.
bool countsTowardShiftRevenue(Order order) {
  if (order.status == OrderStatus.cancelled) return false;
  if (isPendingPickupPayment(order)) return false;
  if (isWamdExcludedFromShiftRevenue(order)) return false;
  return true;
}

List<Order> unsettledPickupOrders(Iterable<Order> orders) =>
    pendingPosPickupOrders(orders);