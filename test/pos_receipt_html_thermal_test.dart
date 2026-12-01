import 'package:flutter_test/flutter_test.dart';

import 'package:almenupro/models/invoice_language.dart';
import 'package:almenupro/models/order.dart';
import 'package:almenupro/services/pos_print_settings_service.dart';
import 'package:almenupro/utils/pos_receipt_html.dart';

void main() {
  test('80mm receipt uses zero @page margin', () {
    final order = Order(
      id: 't1',
      customerName: 'عميل',
      phone: '96550000000',
      address: 'العارضية',
      items: const [
        OrderLineItem(
          menuItemId: '1',
          name: 'شاي',
          quantity: 1,
          unitPrice: 0.5,
          selectedOptions: [],
        ),
      ],
      totalPrice: 0.5,
      orderType: OrderType.pickup,
      status: OrderStatus.confirmed,
      createdAt: DateTime.utc(2026, 1, 1),
      paymentMethod: 'كاش',
    );

    final html = PosReceiptHtml.build(
      order: order,
      restaurantName: 'Molton',
      kind: PosReceiptKind.customer,
      widthMm: 80,
      fontSize: PosPrintFontSize.medium,
      language: InvoiceLanguage.arabic,
    );

    expect(html, contains('@page { size: 80.00mm auto; margin: 0; }'));
    expect(html, contains('padding: 3mm 4mm 8mm'));
  });
}