import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum PosPrintFontSize {
  small,
  medium,
  large;

  String get labelAr => switch (this) {
        PosPrintFontSize.small => 'صغير',
        PosPrintFontSize.medium => 'متوسط',
        PosPrintFontSize.large => 'كبير',
      };

  static PosPrintFontSize fromStorage(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'small':
        return PosPrintFontSize.small;
      case 'large':
        return PosPrintFontSize.large;
      default:
        return PosPrintFontSize.medium;
    }
  }
}

enum PosPrintPaperPreset {
  mm58,
  mm80,
  custom;

  static PosPrintPaperPreset fromStorage(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'mm58':
      case '58':
        return PosPrintPaperPreset.mm58;
      case 'custom':
        return PosPrintPaperPreset.custom;
      default:
        return PosPrintPaperPreset.mm80;
    }
  }
}

/// Workstation-local thermal printer preferences for the POS.
class PosPrintSettings {
  const PosPrintSettings({
    this.paperPreset = PosPrintPaperPreset.mm80,
    this.customWidthMm = 80,
    this.copies = 1,
    this.autoPrintCustomer = true,
    this.autoPrintKitchen = true,
    this.fontSize = PosPrintFontSize.medium,
    this.qzPrinterName = '',
    this.qzKitchenPrinterName = '',
    this.qzCashierPrinterName = '',
    this.networkPrintEnabled = false,
    this.cashierPrinterIp = '',
    this.cashierPrinterPort = 9100,
    this.kitchenPrinterIp = '',
    this.kitchenPrinterPort = 9100,
    this.printBridgeUrl = 'http://127.0.0.1:9105',
  });

  final PosPrintPaperPreset paperPreset;
  final double customWidthMm;
  final int copies;
  final bool autoPrintCustomer;
  final bool autoPrintKitchen;
  final PosPrintFontSize fontSize;
  final String qzPrinterName;
  final String qzKitchenPrinterName;
  final String qzCashierPrinterName;
  final bool networkPrintEnabled;
  final String cashierPrinterIp;
  final int cashierPrinterPort;
  final String kitchenPrinterIp;
  final int kitchenPrinterPort;
  final String printBridgeUrl;

  double get widthMm => switch (paperPreset) {
        PosPrintPaperPreset.mm58 => 58,
        PosPrintPaperPreset.mm80 => 80,
        PosPrintPaperPreset.custom => customWidthMm.clamp(40, 120),
      };

  String ipForKind({required bool kitchen}) =>
      kitchen ? kitchenPrinterIp.trim() : cashierPrinterIp.trim();

  int portForKind({required bool kitchen}) =>
      (kitchen ? kitchenPrinterPort : cashierPrinterPort).clamp(1, 65535);

  bool get hasKitchenNetworkTarget =>
      networkPrintEnabled && kitchenPrinterIp.trim().isNotEmpty;

  bool get hasCashierNetworkTarget =>
      networkPrintEnabled && cashierPrinterIp.trim().isNotEmpty;

  String qzPrinterForKind({required bool kitchen}) {
    final specific =
        kitchen ? qzKitchenPrinterName.trim() : qzCashierPrinterName.trim();
    if (specific.isNotEmpty) return specific;
    return qzPrinterName.trim();
  }

  PosPrintSettings copyWith({
    PosPrintPaperPreset? paperPreset,
    double? customWidthMm,
    int? copies,
    bool? autoPrintCustomer,
    bool? autoPrintKitchen,
    PosPrintFontSize? fontSize,
    String? qzPrinterName,
    String? qzKitchenPrinterName,
    String? qzCashierPrinterName,
    bool? networkPrintEnabled,
    String? cashierPrinterIp,
    int? cashierPrinterPort,
    String? kitchenPrinterIp,
    int? kitchenPrinterPort,
    String? printBridgeUrl,
  }) {
    return PosPrintSettings(
      paperPreset: paperPreset ?? this.paperPreset,
      customWidthMm: customWidthMm ?? this.customWidthMm,
      copies: copies ?? this.copies,
      autoPrintCustomer: autoPrintCustomer ?? this.autoPrintCustomer,
      autoPrintKitchen: autoPrintKitchen ?? this.autoPrintKitchen,
      fontSize: fontSize ?? this.fontSize,
      qzPrinterName: qzPrinterName ?? this.qzPrinterName,
      qzKitchenPrinterName:
          qzKitchenPrinterName ?? this.qzKitchenPrinterName,
      qzCashierPrinterName:
          qzCashierPrinterName ?? this.qzCashierPrinterName,
      networkPrintEnabled: networkPrintEnabled ?? this.networkPrintEnabled,
      cashierPrinterIp: cashierPrinterIp ?? this.cashierPrinterIp,
      cashierPrinterPort: cashierPrinterPort ?? this.cashierPrinterPort,
      kitchenPrinterIp: kitchenPrinterIp ?? this.kitchenPrinterIp,
      kitchenPrinterPort: kitchenPrinterPort ?? this.kitchenPrinterPort,
      printBridgeUrl: printBridgeUrl ?? this.printBridgeUrl,
    );
  }
}

class PosPrintSettingsService extends ChangeNotifier {
  PosPrintSettingsService._();

  static final PosPrintSettingsService instance = PosPrintSettingsService._();

  static const _keyPreset = 'pos_print_paper_preset';
  static const _keyCustomWidth = 'pos_print_custom_width_mm';
  static const _keyCopies = 'pos_print_copies';
  static const _keyAutoCustomer = 'pos_auto_print_customer';
  static const _keyAutoKitchen = 'pos_auto_print_kitchen';
  static const _keyFontSize = 'pos_print_font_size';
  static const _keyQzPrinter = 'pos_qz_printer_name';
  static const _keyQzKitchen = 'pos_qz_kitchen_printer_name';
  static const _keyQzCashier = 'pos_qz_cashier_printer_name';
  static const _keyNetworkEnabled = 'pos_net_print_enabled';
  static const _keyCashierIp = 'pos_cashier_printer_ip';
  static const _keyCashierPort = 'pos_cashier_printer_port';
  static const _keyKitchenIp = 'pos_kitchen_printer_ip';
  static const _keyKitchenPort = 'pos_kitchen_printer_port';
  static const _keyBridgeUrl = 'pos_print_bridge_url';

  PosPrintSettings _settings = const PosPrintSettings();
  var _initialized = false;

  PosPrintSettings get settings => _settings;
  bool get isInitialized => _initialized;

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _settings = PosPrintSettings(
        paperPreset: PosPrintPaperPreset.fromStorage(prefs.getString(_keyPreset)),
        customWidthMm: prefs.getDouble(_keyCustomWidth) ?? 80,
        copies: (prefs.getInt(_keyCopies) ?? 1).clamp(1, 5),
        autoPrintCustomer: prefs.getBool(_keyAutoCustomer) ?? true,
        autoPrintKitchen: prefs.getBool(_keyAutoKitchen) ?? true,
        fontSize: PosPrintFontSize.fromStorage(prefs.getString(_keyFontSize)),
        qzPrinterName: prefs.getString(_keyQzPrinter) ?? '',
        qzKitchenPrinterName: prefs.getString(_keyQzKitchen) ?? '',
        qzCashierPrinterName: prefs.getString(_keyQzCashier) ?? '',
        networkPrintEnabled: prefs.getBool(_keyNetworkEnabled) ?? false,
        cashierPrinterIp: prefs.getString(_keyCashierIp) ?? '',
        cashierPrinterPort: (prefs.getInt(_keyCashierPort) ?? 9100).clamp(1, 65535),
        kitchenPrinterIp: prefs.getString(_keyKitchenIp) ?? '',
        kitchenPrinterPort: (prefs.getInt(_keyKitchenPort) ?? 9100).clamp(1, 65535),
        printBridgeUrl:
            prefs.getString(_keyBridgeUrl)?.trim().isNotEmpty == true
            ? prefs.getString(_keyBridgeUrl)!.trim()
            : 'http://127.0.0.1:9105',
      );
    } catch (error) {
      if (kDebugMode) {
        debugPrint('PosPrintSettings load failed: $error');
      }
    }
    _initialized = true;
    notifyListeners();
  }

  Future<void> save(PosPrintSettings next) async {
    _settings = next.copyWith(
      copies: next.copies.clamp(1, 5),
      customWidthMm: next.customWidthMm.clamp(40, 120),
    );
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyPreset, _settings.paperPreset.name);
    await prefs.setDouble(_keyCustomWidth, _settings.customWidthMm);
    await prefs.setInt(_keyCopies, _settings.copies);
    await prefs.setBool(_keyAutoCustomer, _settings.autoPrintCustomer);
    await prefs.setBool(_keyAutoKitchen, _settings.autoPrintKitchen);
    await prefs.setString(_keyFontSize, _settings.fontSize.name);
    await prefs.setString(_keyQzPrinter, _settings.qzPrinterName);
    await prefs.setString(_keyQzKitchen, _settings.qzKitchenPrinterName);
    await prefs.setString(_keyQzCashier, _settings.qzCashierPrinterName);
    await prefs.setBool(_keyNetworkEnabled, _settings.networkPrintEnabled);
    await prefs.setString(_keyCashierIp, _settings.cashierPrinterIp);
    await prefs.setInt(_keyCashierPort, _settings.cashierPrinterPort);
    await prefs.setString(_keyKitchenIp, _settings.kitchenPrinterIp);
    await prefs.setInt(_keyKitchenPort, _settings.kitchenPrinterPort);
    await prefs.setString(_keyBridgeUrl, _settings.printBridgeUrl);
  }
}
