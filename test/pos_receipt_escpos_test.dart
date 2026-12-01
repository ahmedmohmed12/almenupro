import 'package:flutter_test/flutter_test.dart';

import 'package:almenupro/models/invoice_language.dart';
import 'package:almenupro/models/order.dart';
import 'package:almenupro/utils/pos_receipt_escpos.dart';
import 'package:almenupro/utils/pos_receipt_html.dart';

void main() {
  test('kitchen ticket excludes payment totals', () {
    final order = Order(
      id: 'ord_1',
      customerName: 'أحمد',
      phone: '96550000000',
      address: 'العارضية',
      items: const [
        OrderLineItem(
          menuItemId: '1',
          name: 'شاي',
          quantity: 2,
          unitPrice: 0.5,
          selectedOptions: [],
        ),
      ],
      totalPrice: 1.0,
      orderType: OrderType.delivery,
      status: OrderStatus.confirmed,
      createdAt: DateTime.utc(2026, 1, 1, 12),
      paymentMethod: 'كاش',
    );

    final kitchen = PosReceiptEscPos.build(
      order: order,
      restaurantName: 'Molton',
      kind: PosReceiptKind.kitchen,
      language: InvoiceLanguage.arabic,
    );
    final customer = PosReceiptEscPos.build(
      order: order,
      restaurantName: 'Molton',
      kind: PosReceiptKind.customer,
      language: InvoiceLanguage.arabic,
    );

    expect(kitchen, contains('تذكرة المطبخ'));
    expect(kitchen, isNot(contains('المطلوب')));
    expect(customer, contains('فاتورة'));
    expect(customer, contains('المطلوب'));
  });
}