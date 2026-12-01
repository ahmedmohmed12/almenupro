import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/sales_platform_config.dart';
import '../../utils/menu_platform_pricing.dart';

/// Dynamic per-channel price fields for menu item editor.
class MenuPlatformPricesEditor extends StatelessWidget {
  const MenuPlatformPricesEditor({
    super.key,
    required this.platforms,
    required this.controllers,
  });

  final List<SalesPlatformConfig> platforms;
  final Map<String, TextEditingController> controllers;

  @override
  Widget build(BuildContext context) {
    final channels = buildPricingChannels(platforms);
    if (channels.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'أسعار حسب القناة (اختياري)',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
        const SizedBox(height: 4),
        const Text(
          'اترك الحقل فارغاً للرجوع للسعر الأساسي. تظهر المنصات الجديدة تلقائياً.',
          style: TextStyle(fontSize: 12, color: Colors.black54),
        ),
        const SizedBox(height: 8),
        ...channels.map((channel) {
          final controller = controllers[channel.id] ?? TextEditingController();
          controllers.putIfAbsent(channel.id, () => controller);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              decoration: InputDecoration(
                labelText: '${channel.name} (${channel.id})',
                hintText: 'سعر أساسي',
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
          );
        }),
      ],
    );
  }
}

Map<String, double> platformPricesFromControllers(
  Map<String, TextEditingController> controllers,
) {
  final out = <String, double>{};
  for (final entry in controllers.entries) {
    final text = entry.value.text.trim();
    if (text.isEmpty) continue;
    final value = double.tryParse(text);
    if (value == null || value <= 0) continue;
    out[entry.key] = double.parse(value.toStringAsFixed(3));
  }
  return out;
}