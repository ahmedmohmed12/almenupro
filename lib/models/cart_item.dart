import 'menu_item.dart';
import '../utils/menu_platform_pricing.dart';

class SelectedOption {
  const SelectedOption({
    required this.group,
    required this.name,
    required this.price,
  });

  final String group;
  final String name;
  final double price;

  factory SelectedOption.fromMap(Map<String, dynamic> map) {
    return SelectedOption(
      group: map['group'] as String? ?? '',
      name: map['name'] as String? ?? '',
      price: (map['price'] as num?)?.toDouble() ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'group': group,
      'name': name,
      'price': price,
    };
  }
}

class CartItem {
  CartItem({
    required this.id,
    required this.menuItem,
    required this.selectedOptions,
    required this.quantity,
    this.specialNotes,
    this.offerId,
    this.originalUnitPrice,
    this.bundleItemIds = const [],
    this.isSentToKitchen = false,
    this.sentToKitchenAt,
    this.pricingChannelId,
    this.pricingAliases = const [],
    this.lockedUnitPrice,
    this.isSpinGift = false,
    this.spinClaimId,
  });

  final String id;
  final MenuItem menuItem;
  final List<SelectedOption> selectedOptions;
  final int quantity;
  final String? specialNotes;
  final String? offerId;
  final double? originalUnitPrice;
  final List<int> bundleItemIds;
  final bool isSentToKitchen;
  final DateTime? sentToKitchenAt;
  /// Sales channel used when this line was priced (POS / platform).
  final String? pricingChannelId;
  final List<String> pricingAliases;
  /// Snapshot at invoice time — immune to later channel repricing.
  final double? lockedUnitPrice;
  final bool isSpinGift;
  final String? spinClaimId;

  double get unitPrice {
    if (lockedUnitPrice != null) return lockedUnitPrice!;
    final modifiers =
        selectedOptions.fold<double>(0, (sum, option) => sum + option.price);
    final base = resolveMenuItemPlatformPrice(
      menuItem,
      pricingChannelId,
      extraAliases: pricingAliases,
    );
    return base + modifiers;
  }

  double get listedUnitPrice => originalUnitPrice ?? unitPrice;

  double get totalPrice => unitPrice * quantity;

  double get listedTotalPrice => listedUnitPrice * quantity;

  bool get hasOfferPrice =>
      originalUnitPrice != null && originalUnitPrice! > unitPrice + 0.0005;

  CartItem copyWith({
    String? id,
    MenuItem? menuItem,
    List<SelectedOption>? selectedOptions,
    int? quantity,
    String? specialNotes,
    String? offerId,
    double? originalUnitPrice,
    List<int>? bundleItemIds,
    bool? isSentToKitchen,
    DateTime? sentToKitchenAt,
    String? pricingChannelId,
    List<String>? pricingAliases,
    double? lockedUnitPrice,
    bool? isSpinGift,
    String? spinClaimId,
  }) {
    return CartItem(
      id: id ?? this.id,
      menuItem: menuItem ?? this.menuItem,
      selectedOptions: selectedOptions ?? this.selectedOptions,
      quantity: quantity ?? this.quantity,
      specialNotes: specialNotes ?? this.specialNotes,
      offerId: offerId ?? this.offerId,
      originalUnitPrice: originalUnitPrice ?? this.originalUnitPrice,
      bundleItemIds: bundleItemIds ?? this.bundleItemIds,
      isSentToKitchen: isSentToKitchen ?? this.isSentToKitchen,
      sentToKitchenAt: sentToKitchenAt ?? this.sentToKitchenAt,
      pricingChannelId: pricingChannelId ?? this.pricingChannelId,
      pricingAliases: pricingAliases ?? this.pricingAliases,
      lockedUnitPrice: lockedUnitPrice ?? this.lockedUnitPrice,
      isSpinGift: isSpinGift ?? this.isSpinGift,
      spinClaimId: spinClaimId ?? this.spinClaimId,
    );
  }

  CartItem frozenForInvoice() => copyWith(lockedUnitPrice: unitPrice);

  static List<CartItem> freezeLinesForInvoice(List<CartItem> lines) =>
      lines.map((row) => row.frozenForInvoice()).toList();
}
