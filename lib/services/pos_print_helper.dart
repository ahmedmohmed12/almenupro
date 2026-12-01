import 'package:flutter/foundation.dart';

import '../models/delivery_address_details.dart';
import '../models/invoice_language.dart';
import '../models/order.dart';
import '../models/pos_role.dart';
import '../utils/kitchen_modification_delta.dart';
import '../utils/pos_receipt_html.dart';
import 'admin_auth_service.dart';
import 'pos_operations_service.dart';
import 'pos_network_print_service.dart';
import 'pos_print_service.dart';
import 'pos_print_settings_service.dart';
import 'pos_print_user_feedback.dart';
import 'qz_tray_print_service.dart';
import 'restaurant_settings_service.dart';
import '../utils/pos_receipt_escpos.dart';

/// Central POS print entry — applies workstation printer settings.
abstract final class PosPrintHelper {
  static Future<void> ensureReady() async {
    await PosPrintSettingsService.instance.initialize();
    if (RestaurantSettingsService.instance.cached == null) {
      await RestaurantSettingsService.instance.load();
    }
  }

  static InvoiceLanguage get invoiceLanguage =>
      RestaurantSettingsService.instance.cached?.invoiceLanguage ??
      InvoiceLanguage.arabic;

  static PosPrintSettings get settings =>
      PosPrintSettingsService.instance.settings;

  static bool get canPrint =>
      AdminAuthService.instance.isKitchen ||
      PosOperationsService.instance.allows(PosPermissionKeys.printInvoice);

  static String get restaurantName {
    final name = AdminAuthService.instance.restaurantName?.trim();
    if (name != null && name.isNotEmpty) return name;
    return 'AlMenuPro';
  }

  static String? get restaurantPhone {
    final settings = RestaurantSettingsService.instance.cached;
    final phone = settings?.fullWhatsappNumber.trim();
    if (phone != null && phone.isNotEmpty) return phone;
    return settings?.whatsappPhone.trim().isNotEmpty == true
        ? settings!.whatsappPhone.trim()
        : null;
  }

  static String? get restaurantAddress {
    final description = RestaurantSettingsService
        .instance
        .cached
        ?.restaurantDescription
        .trim();
    if (description == null || description.isEmpty) return null;
    return description;
  }

  static String? get restaurantLogoUrl {
    final url = RestaurantSettingsService.instance.cached?.logoUrl.trim();
    if (url == null || url.isEmpty) return null;
    return url;
  }

  static String buildHtml({
    required Order order,
    required PosReceiptKind kind,
    PosPrintSettings? overrideSettings,
    InvoiceLanguage? language,
  }) {
    final cfg = overrideSettings ?? settings;
    return PosReceiptHtml.build(
      order: order,
      restaurantName: restaurantName,
      kind: kind,
      restaurantPhone: restaurantPhone,
      restaurantAddress: restaurantAddress,
      restaurantLogoUrl: restaurantLogoUrl,
      widthMm: cfg.widthMm,
      fontSize: cfg.fontSize,
      language: language ?? invoiceLanguage,
    );
  }

  static Future<void> printOrder({
    required Order order,
    required PosReceiptKind kind,
    PosPrintSettings? overrideSettings,
    InvoiceLanguage? language,
    bool ignorePermission = false,
  }) async {
    await ensureReady();
    if (!ignorePermission && !canPrint) return;

    final cfg = overrideSettings ?? settings;
    final html = buildHtml(
      order: order,
      kind: kind,
      overrideSettings: cfg,
      language: language,
    );
    if (html.trim().isEmpty) return;

    final copies = cfg.copies.clamp(1, 5);
    final escposText = PosReceiptEscPos.build(
      order: order,
      restaurantName: restaurantName,
      kind: kind,
      restaurantPhone: restaurantPhone,
      restaurantAddress: restaurantAddress,
      widthMm: cfg.widthMm,
      fontSize: cfg.fontSize,
      language: language ?? invoiceLanguage,
    );
    await _dispatchPrint(
      kind: kind,
      html: html,
      escposText: escposText,
      orderId: order.id,
      cfg: cfg,
      copies: copies,
    );
  }

  /// Always prints a kitchen 80mm ticket: QZ Tray first, browser print fallback.
  static Future<bool> printIncomingAcceptance({
    required Order order,
    required PosReceiptKind kind,
  }) async {
    final shift = PosOperationsService.instance.activeShift;
    if (shift == null || !shift.isOpen) {
      debugPrint(
        'Kitchen print skipped for ${order.id}: no open cashier shift.',
      );
      return false;
    }
    await ensureReady();
    final cfg = settings.copyWith(
      paperPreset: PosPrintPaperPreset.mm80,
      copies: 1,
    );
    final html = buildHtml(order: order, kind: kind, overrideSettings: cfg);
    if (html.trim().isEmpty) return false;

    final escposText = PosReceiptEscPos.build(
      order: order,
      restaurantName: restaurantName,
      kind: kind,
      restaurantPhone: restaurantPhone,
      restaurantAddress: restaurantAddress,
      widthMm: 80,
      fontSize: cfg.fontSize,
      language: invoiceLanguage,
    );
    return _dispatchPrint(
      kind: kind,
      html: html,
      escposText: escposText,
      orderId: order.id,
      cfg: cfg,
      copies: 1,
    );
  }

  static Future<bool> _tryNetworkPrint({
    required PosReceiptKind kind,
    required String text,
    required PosPrintSettings cfg,
    required int copies,
  }) async {
    final isKitchen = kind == PosReceiptKind.kitchen;
    if (isKitchen) {
      if (!cfg.hasKitchenNetworkTarget) return false;
    } else {
      if (!cfg.hasCashierNetworkTarget) return false;
    }

    final target = isKitchen
        ? PosNetworkPrintTarget.kitchen
        : PosNetworkPrintTarget.cashier;
    final ip = cfg.ipForKind(kitchen: isKitchen);
    final port = cfg.portForKind(kitchen: isKitchen);

    final result = await printToNetworkPrinter(
      target: target,
      ip: ip,
      port: port,
      payload: text,
      bridgeUrl: cfg.printBridgeUrl,
      copies: copies,
    );
    if (result.ok) {
      PosPrintUserFeedback.notify(
        isKitchen
            ? 'تمت الطباعة على طابعة المطبخ'
            : 'تمت الطباعة على طابعة الكاشير',
      );
      return true;
    }

    final message = result.error ?? 'تعذرت الطباعة عبر الشبكة';
    PosPrintUserFeedback.notify(message, isError: true);
    return false;
  }

  static Future<void> printTest({
    required PosReceiptKind kind,
    PosPrintSettings? overrideSettings,
    InvoiceLanguage? language,
  }) async {
    final order = buildTestOrder(language: language);
    await printOrder(
      order: order,
      kind: kind,
      overrideSettings: overrideSettings,
      language: language,
      ignorePermission: true,
    );
  }

  static Future<bool> _tryQzSilentPrint({
    required String html,
    required String orderId,
    required int copies,
    required double widthMm,
    required PosReceiptKind kind,
    required PosPrintSettings cfg,
  }) async {
    try {
      final printerName = cfg.qzPrinterForKind(kitchen: kind == PosReceiptKind.kitchen);
      return await printReceiptSilently({
        'html': html,
        'printerName': printerName,
        'widthMm': widthMm,
        'copies': copies,
        'orderId': orderId,
      });
    } catch (_) {
      return false;
    }
  }

  static Future<void> printKitchenModification({
    required Order order,
    required KitchenModificationDelta delta,
    bool respectAutoPrint = true,
  }) async {
    if (delta.isEmpty) return;
    await ensureReady();
    if (!canPrint) return;
  final cfg = settings;
  if (respectAutoPrint && !cfg.autoPrintKitchen) return;

    final html = PosReceiptHtml.buildKitchenModification(
      order: order,
      delta: delta,
      restaurantName: restaurantName,
      restaurantPhone: restaurantPhone,
      widthMm: cfg.widthMm,
      fontSize: cfg.fontSize,
      language: invoiceLanguage,
    );
    if (html.trim().isEmpty) return;

    final escposText = PosReceiptEscPos.buildKitchenModification(
      order: order,
      delta: delta,
      restaurantName: restaurantName,
      restaurantPhone: restaurantPhone,
      widthMm: cfg.widthMm,
      language: invoiceLanguage,
    );
    await _dispatchPrint(
      kind: PosReceiptKind.kitchen,
      html: html,
      escposText: escposText,
      orderId: '${order.id}-mod',
      cfg: cfg,
      copies: 1,
    );
  }

  static Future<bool> _dispatchPrint({
    required PosReceiptKind kind,
    required String html,
    required String escposText,
    required String orderId,
    required PosPrintSettings cfg,
    required int copies,
  }) async {
    final isKitchen = kind == PosReceiptKind.kitchen;
    if (escposText.trim().isNotEmpty) {
      final networkOk = await _tryNetworkPrint(
        kind: kind,
        text: escposText,
        cfg: cfg,
        copies: copies,
      );
      if (networkOk) return true;
    }

    final silent = await _tryQzSilentPrint(
      html: html,
      orderId: orderId,
      copies: copies,
      widthMm: cfg.widthMm,
      kind: kind,
      cfg: cfg,
    );
    if (silent) {
      PosPrintUserFeedback.notify(
        isKitchen
            ? 'تمت طباعة تذكرة المطبخ (QZ)'
            : 'تمت طباعة الفاتورة (QZ)',
      );
      return true;
    }

    for (var i = 0; i < copies; i++) {
      await printPosReceiptHtml(html, zeroClick: true);
      if (i < copies - 1) {
        await Future<void>.delayed(const Duration(milliseconds: 650));
      }
    }
    PosPrintUserFeedback.notify(
      isKitchen
          ? 'تم إرسال تذكرة المطبخ للطباعة (80mm)'
          : 'تم إرسال الفاتورة للطباعة (80mm)',
    );
    return true;
  }

  static Future<void> printIfAuto({
    required Order order,
    required PosReceiptKind kind,
  }) async {
    await ensureReady();
    if (!canPrint) return;
    final cfg = settings;
    final enabled = kind == PosReceiptKind.kitchen
        ? cfg.autoPrintKitchen
        : cfg.autoPrintCustomer;
    if (!enabled) return;
    await printOrder(order: order, kind: kind);
  }

  static Order buildTestOrder({InvoiceLanguage? language}) {
    final ar = (language ?? invoiceLanguage).isArabic;
    return Order(
      id: 'test-print',
      customerName: ar ? 'خالد علي' : 'Khaled Ali',
      phone: '96555776269',
      address: ar ? 'قطعة 8، شارع 1، بيت 35' : 'block 8, street 1, 35',
      items: [
        OrderLineItem(
          menuItemId: 'test-1',
          name: ar ? 'بلاليط' : 'Balaleet',
          quantity: 1,
          unitPrice: 1.250,
          selectedOptions: const [],
        ),
        OrderLineItem(
          menuItemId: 'test-2',
          name: ar ? 'شاي كرك' : 'Karaks tea',
          quantity: 2,
          unitPrice: 0.350,
          selectedOptions: const [],
          specialNotes: ar ? 'بدون سكر' : 'No sugar',
        ),
      ],
      totalPrice: 1.950,
      orderType: OrderType.delivery,
      status: OrderStatus.confirmed,
      createdAt: DateTime.now().toUtc(),
      invoiceNumber: '5393',
      paymentMethod: ar ? 'كاش' : 'Cash',
      subtotal: 1.950,
      deliveryFee: 0,
      orderSource: 'pos',
      governorate: 'الفروانية',
      areaName: 'العارضية',
      addressDetails: const DeliveryAddressDetails(
        block: '8',
        street: '1',
        houseNumber: '35',
      ),
    );
  }
}
