import 'package:intl/intl.dart';

import '../models/invoice_language.dart';
import '../models/order.dart';
import '../services/pos_print_settings_service.dart';
import 'kitchen_modification_delta.dart';
import 'pos_receipt_html.dart';

/// Plain-text thermal receipt for the local ESC/POS print bridge (kitchen vs cashier).
class PosReceiptEscPos {
  static String build({
    required Order order,
    required String restaurantName,
    required PosReceiptKind kind,
    String? restaurantPhone,
    String? restaurantAddress,
    double? widthMm,
    PosPrintFontSize fontSize = PosPrintFontSize.medium,
    InvoiceLanguage language = InvoiceLanguage.arabic,
  }) {
    final ar = language.isArabic;
    final w = (widthMm ?? 80).clamp(40.0, 120.0);
    final cols = w <= 58 ? 24 : 32;
    final time = DateFormat('hh:mm a').format(order.createdAt.toLocal());
    final dateLine = DateFormat('yyyy-MM-dd').format(order.createdAt.toLocal());
    final orderId = order.invoiceNumber ?? order.id;
    final isKitchen = kind == PosReceiptKind.kitchen;
    final title = isKitchen
        ? (ar ? 'تذكرة المطبخ' : 'Kitchen ticket')
        : (ar ? 'فاتورة' : 'Invoice');
    final currency = ar ? 'د.ك' : 'KWD';
    final lines = <String>[];

    void add(String line) {
      final trimmed = line.trimRight();
      if (trimmed.isEmpty) return;
      lines.addAll(_wrap(trimmed, cols));
    }

    void sep() => lines.add('-' * cols);

    add(_center(title, cols));
    add(_center(restaurantName, cols));
    final phone = restaurantPhone?.trim();
    if (phone != null && phone.isNotEmpty) add(phone);
    final address = restaurantAddress?.trim();
    if (address != null && address.isNotEmpty) add(address);
    sep();

    final orderTypeLabel = switch (order.orderType) {
      OrderType.pickup => ar ? 'استلام' : 'Pickup',
      OrderType.dineIn => ar ? 'صالة' : 'Dine-in',
      OrderType.delivery => ar ? 'توصيل' : 'Delivery',
      OrderType.scheduledDelivery =>
        ar ? 'توصيل مجدول' : 'Scheduled delivery',
    };
    final defaultPayment = ar ? 'كاش' : 'Cash';
    final paymentLabel = (order.paymentMethod ?? '').trim().isEmpty
        ? defaultPayment
        : order.paymentMethod!.trim();

    add('$orderTypeLabel · $time');
    if (!isKitchen) add('${ar ? 'الدفع' : 'Payment'}: $paymentLabel');

    final kitchenName = (order.targetKitchenName ?? '').trim();
    if (isKitchen && kitchenName.isNotEmpty) {
      add(kitchenName);
    }

    final tableLabel = _tableLabel(order, ar: ar);
    if (isKitchen && tableLabel != null) {
      add('${ar ? 'طاولة' : 'Table'}: $tableLabel');
      add('${ar ? 'الدفع' : 'Payment'}: $paymentLabel');
    }

    add('#$orderId');
    sep();

    final hasCustomerDetails =
        order.customerName.trim().isNotEmpty ||
        order.phone.trim().isNotEmpty ||
        order.address.trim().isNotEmpty;
    final showCustomer =
        !isKitchen ||
        (order.orderType == OrderType.delivery && hasCustomerDetails);
    if (showCustomer && hasCustomerDetails) {
      if (order.customerName.trim().isNotEmpty) add(order.customerName.trim());
      final addr = _customerAddressLine(order, ar: ar);
      if (addr.isNotEmpty) add(addr);
      if (order.phone.trim().isNotEmpty) add(order.phone.trim());
      final instructions = order.deliveryInstructions.trim();
      if (instructions.isNotEmpty) {
        add(ar ? 'تعليمات: $instructions' : 'Notes: $instructions');
      }
      sep();
    }

    for (final item in order.items) {
      if (isKitchen) {
        add('${item.quantity} x ${item.name}');
      } else {
        add(
          '${item.quantity} ${item.name}  ${item.lineTotal.toStringAsFixed(3)}',
        );
      }
      for (final option in item.selectedOptions) {
        add('  + ${option.group}: ${option.name}');
      }
      final notes = item.specialNotes?.trim();
      if (notes != null && notes.isNotEmpty) add('  ($notes)');
    }

    if (!isKitchen) {
      sep();
      final subtotal = order.subtotal ?? order.totalPrice;
      final deliveryFee = order.deliveryFee ?? 0;
      final payable = order.customerPayable;
      add('${ar ? 'المجموع' : 'Subtotal'}: ${subtotal.toStringAsFixed(3)}');
      if (deliveryFee > 0) {
        add(
          '${ar ? 'التوصيل' : 'Delivery'}: ${deliveryFee.toStringAsFixed(3)}',
        );
      }
      add(
        '${ar ? 'المطلوب' : 'Total'}: ${payable.toStringAsFixed(3)} $currency',
      );
    }

    sep();
    add('$dateLine · #${orderId}');
    add(
      isKitchen
          ? (ar ? '— المطبخ —' : '— Kitchen —')
          : (ar ? 'شكراً لطلبك' : 'Thank you'),
    );
    add(restaurantName);

    return lines.join('\n');
  }

  static String buildKitchenModification({
    required Order order,
    required KitchenModificationDelta delta,
    required String restaurantName,
    String? restaurantPhone,
    double? widthMm,
    InvoiceLanguage language = InvoiceLanguage.arabic,
  }) {
    if (delta.isEmpty) return '';
    final ar = language.isArabic;
    final w = (widthMm ?? 80).clamp(40.0, 120.0);
    final cols = w <= 58 ? 24 : 32;
    final orderId = order.invoiceNumber ?? order.id;
    final time = DateFormat('hh:mm a').format(DateTime.now().toLocal());
    final lines = <String>[];

    void add(String line) {
      lines.addAll(_wrap(line.trimRight(), cols));
    }

    add(_center(ar ? 'تعديل مطبخ' : 'Kitchen update', cols));
    add(_center(restaurantName, cols));
    final phone = restaurantPhone?.trim();
    if (phone != null && phone.isNotEmpty) add(phone);
    add('#$orderId · $time');
    final tableLabel = _tableLabel(order, ar: ar);
    if (tableLabel != null) add('${ar ? 'طاولة' : 'Table'}: $tableLabel');

    void section(String title, List<KitchenModificationLine> items) {
      if (items.isEmpty) return;
      add(title);
      for (final line in items) {
        add('${line.quantity} x ${line.name}');
        if (line.detail != null && line.detail!.trim().isNotEmpty) {
          add('  ${line.detail!.trim()}');
        }
        final notes = line.notes?.trim();
        if (notes != null && notes.isNotEmpty) add('  ($notes)');
      }
    }

    section(ar ? 'إضافات' : 'Added', delta.added);
    section(ar ? 'تعديلات' : 'Changed', delta.changed);
    section(ar ? 'إلغاء' : 'Void', delta.voided);
    return lines.join('\n');
  }

  static String? _tableLabel(Order order, {required bool ar}) {
    final number = (order.tableNumber ?? '').trim();
    if (number.isNotEmpty) return number;
    final tableId = (order.tableId ?? '').trim();
    final isDineIn = order.orderType == OrderType.dineIn || tableId.isNotEmpty;
    if (!isDineIn) return null;
    final address = order.address.trim();
    final match = RegExp(r'طاولة\s*([^\s—\-]+)').firstMatch(address);
    return match?.group(1)?.trim();
  }

  static String _customerAddressLine(Order order, {required bool ar}) {
    if (order.address.trim().isNotEmpty) return order.address.trim();
    final parts = <String>[
      if ((order.governorate ?? '').trim().isNotEmpty)
        order.governorate!.trim(),
      if ((order.areaName ?? '').trim().isNotEmpty) order.areaName!.trim(),
    ];
    final details = order.addressDetails;
    if (details != null) {
      if (details.block.trim().isNotEmpty) {
        parts.add(ar ? 'قطعة ${details.block}' : 'Block ${details.block}');
      }
      if (details.street.trim().isNotEmpty) {
        parts.add(ar ? 'شارع ${details.street}' : 'St ${details.street}');
      }
      if (details.houseNumber.trim().isNotEmpty) {
        parts.add(
          ar ? 'بيت ${details.houseNumber}' : 'House ${details.houseNumber}',
        );
      }
    }
    return parts.join(' · ');
  }

  static String _center(String text, int cols) {
    if (text.length >= cols) return text;
    final pad = (cols - text.length) ~/ 2;
    return ' ' * pad + text;
  }

  static List<String> _wrap(String text, int cols) {
    if (text.length <= cols) return [text];
    final out = <String>[];
    var start = 0;
    while (start < text.length) {
      final end = (start + cols).clamp(0, text.length);
      out.add(text.substring(start, end));
      start = end;
    }
    return out;
  }
}