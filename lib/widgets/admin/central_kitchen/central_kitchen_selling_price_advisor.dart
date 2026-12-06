import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/central_kitchen.dart';
import '../../../services/api_service.dart';
import '../inventory/inventory_theme.dart';

enum _OpexMode { none, perUnit, percentOfSales }

enum _OpexPercentSource { manual, fromMonth }

/// مستشار سعر البيع — منفصل عن نافذة إضافة/تعديل المنتج.
Future<void> showCentralKitchenSellingPriceAdvisor({
  required BuildContext context,
  required String restaurantId,
  required CentralKitchenProduct product,
  required ValueChanged<CentralKitchenState> onState,
}) async {
  var opexMode = _OpexMode.none;
  var opexPercentSource = _OpexPercentSource.manual;
  final materialCostCtrl = TextEditingController(
    text: product.unitCost > 0 ? product.unitCost.toStringAsFixed(3) : '',
  );
  final opexPerUnitCtrl = TextEditingController();
  final opexPercentCtrl = TextEditingController(text: '20');
  final profitMarginCtrl = TextEditingController(text: '20');
  final platformCommissionCtrl = TextEditingController();

  double? monthOpexRatio;
  double? monthRevenue;
  double? monthExpenses;
  var loadingMonth = true;

  try {
    final pnl = await ApiService.instance.fetchCentralKitchenPnL(
      restaurantId: restaurantId,
      preset: 'month',
    );
    monthRevenue = pnl.revenue;
    monthExpenses = pnl.expenses;
    if (pnl.revenue > 0.0005) {
      monthOpexRatio = (pnl.expenses / pnl.revenue) * 100;
      opexPercentCtrl.text = monthOpexRatio!.toStringAsFixed(1);
      opexPercentSource = _OpexPercentSource.fromMonth;
    }
  } catch (_) {}
  loadingMonth = false;

  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) {
        final materialCost =
            double.tryParse(materialCostCtrl.text.replaceAll(',', '.')) ?? 0;
        final profitPct =
            (double.tryParse(profitMarginCtrl.text.replaceAll(',', '.')) ?? 20)
                .clamp(0, 95);
        final commPct = double.tryParse(
              platformCommissionCtrl.text.replaceAll(',', '.'),
            ) ??
            0;

        double opexRate = 0;
        double opexFixed = 0;
        switch (opexMode) {
          case _OpexMode.none:
            break;
          case _OpexMode.perUnit:
            opexFixed = double.tryParse(opexPerUnitCtrl.text.replaceAll(',', '.')) ?? 0;
            break;
          case _OpexMode.percentOfSales:
            if (opexPercentSource == _OpexPercentSource.fromMonth &&
                monthOpexRatio != null) {
              opexRate = monthOpexRatio! / 100;
            } else {
              opexRate =
                  (double.tryParse(opexPercentCtrl.text.replaceAll(',', '.')) ?? 0) /
                      100;
            }
            break;
        }

        final marginRate = profitPct / 100;
        final commRate = commPct / 100;
        final denominator = 1 - opexRate - commRate - marginRate;
        double? suggestedPrice;
        double? netPerUnit;
        String? calcError;
        if (materialCost < 0) {
          calcError = 'تكلفة الخامات غير صالحة';
        } else if (denominator <= 0.0005) {
          calcError = 'مجموع النسب (تشغيل + عمولة + مكسب) يجب أن يكون أقل من 100%';
        } else {
          suggestedPrice = (materialCost + opexFixed) / denominator;
          if (suggestedPrice < 0) suggestedPrice = 0;
          final opexAtPrice = opexMode == _OpexMode.percentOfSales
              ? suggestedPrice * opexRate
              : opexFixed;
          final commAtPrice = suggestedPrice * commRate;
          netPerUnit =
              suggestedPrice - materialCost - opexAtPrice - commAtPrice;
        }

        return AlertDialog(
          title: Text('مستشار سعر البيع — ${product.name}'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: materialCostCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                    ],
                    decoration: InputDecoration(
                      labelText: 'تكلفة الخامات للوحدة (د.ك)',
                      border: const OutlineInputBorder(),
                      helperText: product.recipe.any((r) => r.isDough)
                          ? 'تشمل تكلفة العجنة من الوصفة + بقية المكونات'
                          : 'من الوصفة أو إدخال يدوي',
                    ),
                    onChanged: (_) => setLocal(() {}),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'تكلفة التشغيل (اختياري)',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('بدون'),
                        selected: opexMode == _OpexMode.none,
                        onSelected: (_) => setLocal(() => opexMode = _OpexMode.none),
                      ),
                      ChoiceChip(
                        label: const Text('مباشر / وحدة'),
                        selected: opexMode == _OpexMode.perUnit,
                        onSelected: (_) => setLocal(() => opexMode = _OpexMode.perUnit),
                      ),
                      ChoiceChip(
                        label: const Text('نسبة من المبيعات'),
                        selected: opexMode == _OpexMode.percentOfSales,
                        onSelected: (_) =>
                            setLocal(() => opexMode = _OpexMode.percentOfSales),
                      ),
                    ],
                  ),
                  if (opexMode == _OpexMode.perUnit) ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: opexPerUnitCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'تشغيل لكل وحدة (د.ك)',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setLocal(() {}),
                    ),
                  ],
                  if (opexMode == _OpexMode.percentOfSales) ...[
                    const SizedBox(height: 8),
                    if (loadingMonth)
                      const LinearProgressIndicator()
                    else if (monthRevenue != null && monthExpenses != null)
                      Text(
                        'الشهر الحالي: مصاريف ${monthExpenses!.toStringAsFixed(3)} ÷ مبيعات صرف ${monthRevenue!.toStringAsFixed(3)}'
                        '${monthOpexRatio != null ? ' ≈ ${monthOpexRatio!.toStringAsFixed(1)}%' : ''}',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      children: [
                        ChoiceChip(
                          label: const Text('نسبة يدوية'),
                          selected: opexPercentSource == _OpexPercentSource.manual,
                          onSelected: (_) => setLocal(
                            () => opexPercentSource = _OpexPercentSource.manual,
                          ),
                        ),
                        ChoiceChip(
                          label: const Text('من مبيعات الشهر'),
                          selected: opexPercentSource == _OpexPercentSource.fromMonth,
                          onSelected: monthOpexRatio == null
                              ? null
                              : (_) => setLocal(
                                    () => opexPercentSource =
                                        _OpexPercentSource.fromMonth,
                                  ),
                        ),
                      ],
                    ),
                    if (opexPercentSource == _OpexPercentSource.manual) ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: opexPercentCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'نسبة التشغيل من المبيعات %',
                          border: OutlineInputBorder(),
                          hintText: 'مثل 20',
                        ),
                        onChanged: (_) => setLocal(() {}),
                      ),
                    ],
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: profitMarginCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'نسبة المكسب المستهدفة %',
                      border: OutlineInputBorder(),
                      helperText: 'صافي الربح ÷ سعر البيع',
                    ),
                    onChanged: (_) => setLocal(() {}),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: platformCommissionCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'عمولة المنصة % (اختياري)',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setLocal(() {}),
                  ),
                  const SizedBox(height: 16),
                  if (calcError != null)
                    Text(calcError, style: const TextStyle(color: Colors.red))
                  else if (suggestedPrice != null && netPerUnit != null)
                    Card(
                      color: const Color(0xFFFFF7ED),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'السعر المقترح: ${suggestedPrice.toStringAsFixed(3)} د.ك',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 18,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'صافي الربح المتوقع للوحدة: ${netPerUnit.toStringAsFixed(3)} د.ك '
                              '(${profitPct.toStringAsFixed(1)}% من السعر)',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            Text(
                              'الحالي: ${product.unitPrice.toStringAsFixed(3)} د.ك',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: InventoryTheme.burgundy),
              onPressed: suggestedPrice == null || suggestedPrice <= 0
                  ? null
                  : () async {
                      try {
                        final next = await ApiService.instance.saveCentralKitchenProduct(
                          restaurantId: restaurantId,
                          id: product.id,
                          name: product.name,
                          unitPrice: suggestedPrice!,
                          recipe: product.recipe
                              .map(
                                (r) => {
                                  'rawMaterialId': r.rawMaterialId,
                                  'qtyPerUnit': r.qtyPerUnit,
                                },
                              )
                              .toList(),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        onState(next);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'تم اعتماد السعر ${suggestedPrice!.toStringAsFixed(3)} د.ك للمنتج',
                              ),
                            ),
                          );
                        }
                      } catch (error) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text('$error')),
                          );
                        }
                      }
                    },
              child: const Text('اعتماد السعر للمنتج'),
            ),
          ],
        );
      },
    ),
  );
}