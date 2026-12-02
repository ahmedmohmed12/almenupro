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

double? lookupPlatformPrice(
  Map<String, double> map,
  String channel, {
  List<String> extraAliases = const [],
}) {
  if (map.isEmpty || channel.isEmpty) return null;
  final candidates = <String>{
    channel,
    for (final raw in extraAliases) normalizePricingChannelId(raw),
  }..removeWhere((id) => id.isEmpty);

  for (final id in candidates) {
    final direct = map[id];
    if (direct != null && direct > 0) return direct;
  }

  final normalizedEntries = <String, double>{};
  for (final entry in map.entries) {
    final key = normalizePricingChannelId(entry.key);
    if (key.isEmpty || entry.value <= 0) continue;
    normalizedEntries.putIfAbsent(key, () => entry.value);
  }

  for (final id in candidates) {
    if (normalizedEntries[id] != null && normalizedEntries[id]! > 0) {
      return normalizedEntries[id];
    }
  }

  for (final id in candidates) {
    if (id.length < 3) continue;
    for (final entry in normalizedEntries.entries) {
      final key = entry.key;
      if (key.length < 3) continue;
      if (key == id || key.contains(id) || id.contains(key)) {
        return entry.value;
      }
    }
  }

  return null;
}

double resolveMenuItemPlatformPrice(
  MenuItem item,
  String? channelId, {
  List<String> extraAliases = const [],
}) {
  final base = item.price;
  final channel = normalizePricingChannelId(channelId);
  if (channel.isEmpty && extraAliases.isEmpty) return base;
  final hit = lookupPlatformPrice(
    item.platformPrices,
    channel,
    extraAliases: extraAliases,
  );
  if (hit != null && hit > 0) return hit;
  final posAlias = item.platformPrices['pos'];
  if (channel.startsWith('pos_') && posAlias != null && posAlias > 0) {
    return posAlias;
  }
  return base;
}

/// Reprices open POS cart lines for the active sales channel (instant UI + totals).
List<CartItem> repriceCartForChannel(
  List<CartItem> cart,
  String channelId, {
  List<String> extraAliases = const [],
}) {
  if (cart.isEmpty) return cart;
  return [
    for (final row in cart)
      if (row.lockedUnitPrice != null)
        row
      else
        row.copyWith(
          pricingChannelId: channelId,
          pricingAliases: extraAliases,
        ),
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