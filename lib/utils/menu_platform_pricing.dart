import '../models/cart_item.dart';
import '../models/menu_item.dart';
import '../models/sales_platform_config.dart';

class PricingChannel {
  const PricingChannel({required this.id, required this.name});

  final String id;
  final String name;
}

const _builtinLocalChannels = [
  PricingChannel(id: 'pos_dine_in', name: 'طاولات'),
  PricingChannel(id: 'pos_takeaway', name: 'سفري'),
  PricingChannel(id: 'pos_delivery', name: 'توصيل مباشر'),
];

String normalizePricingChannelId(String? raw) {
  return (raw ?? '')
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[\s-]+'), '_');
}

List<PricingChannel> buildPricingChannels(List<SalesPlatformConfig> platforms) {
  final rows = <PricingChannel>[..._builtinLocalChannels];
  final seen = rows.map((row) => row.id).toSet();
  for (final platform in platforms) {
    final id = normalizePricingChannelId(platform.id);
    if (id.isEmpty || seen.contains(id) || id == 'pos') continue;
    seen.add(id);
    rows.add(PricingChannel(id: id, name: platform.name.trim().isEmpty ? id : platform.name));
  }
  return rows;
}

Map<String, double> parsePlatformPrices(Map<String, dynamic>? json) {
  if (json == null) return const {};
  final raw = json['platformPrices'] ?? json['platform_prices'];
  if (raw is! Map) return const {};
  final out = <String, double>{};
  for (final entry in raw.entries) {
    final channel = normalizePricingChannelId(entry.key.toString());
    if (channel.isEmpty) continue;
    final value = entry.value;
    final amount = value is num
        ? value.toDouble()
        : double.tryParse(value?.toString() ?? '');
    if (amount == null || amount <= 0) continue;
    out[channel] = double.parse(amount.toStringAsFixed(3));
  }
  return out;
}

double resolveMenuItemPlatformPrice(MenuItem item, String? channelId) {
  final base = item.price;
  final channel = normalizePricingChannelId(channelId);
  if (channel.isEmpty) return base;
  final map = item.platformPrices;
  final hit = map[channel];
  if (hit != null && hit > 0) return hit;
  final posAlias = map['pos'];
  if (channel.startsWith('pos_') && posAlias != null && posAlias > 0) {
    return posAlias;
  }
  return base;
}

/// Reprices open POS cart lines for the active sales channel (instant UI + totals).
List<CartItem> repriceCartForChannel(
  List<CartItem> cart,
  String channelId,
) {
  if (cart.isEmpty) return cart;
  return [
    for (final row in cart)
      if (row.lockedUnitPrice != null)
        row
      else
        row.copyWith(pricingChannelId: channelId),
  ];
}

String resolvePosPricingChannelId({
  required bool isDineIn,
  required bool isExternalPlatform,
  required String platformId,
  required String orderMode,
}) {
  if (isExternalPlatform) return normalizePricingChannelId(platformId);
  if (isDineIn) return 'pos_dine_in';
  if (orderMode == 'delivery' || orderMode == 'scheduled') return 'pos_delivery';
  return 'pos_takeaway';
}

String resolveOrderSalesChannelId({
  String? orderSource,
  String? orderType,
}) {
  final source = (orderSource ?? '').trim().toLowerCase();
  if (source.contains('dine') || source == 'pos_dine_in') return 'pos_dine_in';
  if (source.isNotEmpty &&
      source != 'pos' &&
      source != 'pickup' &&
      source != 'delivery') {
    return normalizePricingChannelId(source);
  }
  final type = (orderType ?? '').trim().toLowerCase().replaceAll(RegExp(r'[_-]'), '');
  if (type.contains('dine')) return 'pos_dine_in';
  if (type == 'delivery') return 'pos_delivery';
  return 'pos_takeaway';
}