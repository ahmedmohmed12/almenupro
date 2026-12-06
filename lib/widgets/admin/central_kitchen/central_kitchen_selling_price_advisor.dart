import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/central_kitchen.dart';
import '../../../utils/inventory_uom.dart';
import '../../../services/api_service.dart';
import '../inventory/inventory_theme.dart';

enum _OpexMode { none, perUnit, percentOfSales }

enum _OpexPercentSource { manual, fromMonth }

class _RecipeCostBreakdown {
  const _RecipeCostBreakdown({
    required this.doughCost,
    required this.rawCost,
  });

  final double doughCost;
  final double rawCost;

  double get total => doughCost + rawCost;
}

_RecipeCostBreakdown computeRecipeUnitCost({
  required List<CentralKitchenRecipeLine> recipe,
  required List<CentralKitchenRawMaterial> rawMaterials,
  required List<CentralKitchenDoughBatch> doughBatches,
  List<CentralKitchenPrepItem> prepItems = const [],
}) {
  final rawById = {for (final r in rawMaterials) r.id: r};
  final batchById = {for (final b in doughBatches) b.id: b};
  final prepById = {for (final p in prepItems) p.id: p};
  var dough = 0.0;
  var raw = 0.0;
  for (final line in recipe) {
    if (line.qtyPerUnit <= 0) continue;
    if (line.isPrep && line.prepItemId != null) {
      final prep = prepById[line.prepItemId];
      if (prep != null) {
        dough += prep.lineCost(
          line.qtyPerUnit,
          line.consumptionUom ?? prep.recipeUom,
        );
      }
      continue;
    }
    if (line.isDough && line.doughBatchId != null && line.doughBatchId!.isNotEmpty) {
      final prep = prepItems.cast<CentralKitchenPrepItem?>().firstWhere(
            (p) => p?.doughBatchId == line.doughBatchId,
            orElse: () => null,
          );
      if (prep != null) {
        dough += prep.lineCost(line.qtyPerUnit, line.consumptionUom ?? 'g');
        continue;
      }
      final batch = batchById[line.doughBatchId];
      if (batch != null && batch.totalYieldQty > 0) {
        final perUnit = batch.costPerYieldUnit > 0
            ? batch.costPerYieldUnit
            : (batch.totalCost / batch.totalYieldQty);
        dough += perUnit * line.qtyPerUnit;
      }
      continue;
    }
    if (line.rawMaterialId.isEmpty) continue;
    final material = rawById[line.rawMaterialId];
    if (material == null) continue;
    raw += material.unitCostPerRecipeUom * line.qtyPerUnit;
  }
  return _RecipeCostBreakdown(
    doughCost: double.parse(dough.toStringAsFixed(3)),
    rawCost: double.parse(raw.toStringAsFixed(3)),
  );
}

class _RecipeLineCostDetail {
  const _RecipeLineCostDetail({
    required this.label,
    required this.qtyText,
    required this.cost,
  });

  final String label;
  final String qtyText;
  final double cost;
}

List<_RecipeLineCostDetail> recipeLineCostDetails({
  required List<CentralKitchenRecipeLine> recipe,
  required List<CentralKitchenRawMaterial> rawMaterials,
  required List<CentralKitchenDoughBatch> doughBatches,
  List<CentralKitchenPrepItem> prepItems = const [],
}) {
  final rawById = {for (final r in rawMaterials) r.id: r};
  final batchById = {for (final b in doughBatches) b.id: b};
  final prepById = {for (final p in prepItems) p.id: p};
  final rows = <_RecipeLineCostDetail>[];
  for (final line in recipe) {
    if (line.qtyPerUnit <= 0) continue;
    if (line.isPrep && line.prepItemId != null) {
      final prep = prepById[line.prepItemId];
      if (prep == null) continue;
      final uom = line.consumptionUom ?? prep.recipeUom;
      final cost = prep.lineCost(line.qtyPerUnit, uom);
      rows.add(
        _RecipeLineCostDetail(
          label: line.prepItemName ?? prep.name,
          qtyText:
              '${line.qtyPerUnit} ${InventoryUom.labelAr(uom)} (محضّر)',
          cost: cost,
        ),
      );
      continue;
    }
    if (line.isDough && line.doughBatchId != null) {
      final prep = prepItems.cast<CentralKitchenPrepItem?>().firstWhere(
            (p) => p?.doughBatchId == line.doughBatchId,
            orElse: () => null,
          );
      if (prep != null) {
        final uom = line.consumptionUom ?? 'g';
        rows.add(
          _RecipeLineCostDetail(
            label: prep.name,
            qtyText: '${line.qtyPerUnit} ${InventoryUom.labelAr(uom)}',
            cost: prep.lineCost(line.qtyPerUnit, uom),
          ),
        );
        continue;
      }
      final batch = batchById[line.doughBatchId];
      if (batch != null) {
        final per = batch.costPerYieldUnit > 0
            ? batch.costPerYieldUnit
            : (batch.totalYieldQty > 0 ? batch.totalCost / batch.totalYieldQty : 0);
        rows.add(
          _RecipeLineCostDetail(
            label: line.doughBatchName ?? batch.name,
            qtyText: '${line.qtyPerUnit} ${InventoryUom.labelAr(batch.yieldUom)}',
            cost: per * line.qtyPerUnit,
          ),
        );
      }
      continue;
    }
    if (line.rawMaterialId.isEmpty) continue;
    final material = rawById[line.rawMaterialId];
    if (material == null) continue;
    rows.add(
      _RecipeLineCostDetail(
        label: material.name,
        qtyText:
            '${line.qtyPerUnit} ${InventoryUom.labelAr(material.recipeUom)}',
        cost: material.unitCostPerRecipeUom * line.qtyPerUnit,
      ),
    );
  }
  return rows;
}

void _fillMaterialCostFromRecipe({
  required TextEditingController materialCostCtrl,
  required CentralKitchenProduct product,
  required List<CentralKitchenRawMaterial> rawMaterials,
  required List<CentralKitchenDoughBatch> doughBatches,
  List<CentralKitchenPrepItem> prepItems = const [],
  required void Function(_RecipeCostBreakdown) onBreakdown,
}) {
  final breakdown = computeRecipeUnitCost(
    recipe: product.recipe,
    rawMaterials: rawMaterials,
    doughBatches: doughBatches,
    prepItems: prepItems,
  );
  onBreakdown(breakdown);
  final cost = breakdown.total > 0.0005 ? breakdown.total : product.unitCost;
  if (cost > 0.0005) {
    materialCostCtrl.text = cost.toStringAsFixed(3);
  }
}

/// مستشار سعر البيع — منفصل عن نافذة إضافة/تعديل المنتج.
Future<void> showCentralKitchenSellingPriceAdvisor({
  required BuildContext context,
  required String restaurantId,
  required CentralKitchenProduct product,
  required ValueChanged<CentralKitchenState> onState,
  CentralKitchenState? kitchenState,
}) async {
  final rawMaterials = kitchenState?.rawMaterials ?? const <CentralKitchenRawMaterial>[];
  final doughBatches = kitchenState?.doughBatches ?? const <CentralKitchenDoughBatch>[];
  final prepItems = kitchenState?.prepItems ?? const <CentralKitchenPrepItem>[];
  final liveProduct = kitchenState?.products
          .cast<CentralKitchenProduct?>()
          .firstWhere((p) => p?.id == product.id, orElse: () => null) ??
      product;

  var opexMode = _OpexMode.none;
  var opexPercentSource = _OpexPercentSource.manual;
  final materialCostCtrl = TextEditingController();
  var costBreakdown = const _RecipeCostBreakdown(doughCost: 0, rawCost: 0);
  var recipeDetails = recipeLineCostDetails(
    recipe: liveProduct.recipe,
    rawMaterials: rawMaterials,
    doughBatches: doughBatches,
    prepItems: prepItems,
  );
  _fillMaterialCostFromRecipe(
    materialCostCtrl: materialCostCtrl,
    product: liveProduct,
    rawMaterials: rawMaterials,
    doughBatches: doughBatches,
    prepItems: prepItems,
    onBreakdown: (b) => costBreakdown = b,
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
          title: Text('مستشار سعر البيع — ${liveProduct.name}'),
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
                    decoration: const InputDecoration(
                      labelText: 'تكلفة الخامات للوحدة (د.ك)',
                      border: OutlineInputBorder(),
                      helperText: 'محسوبة من الوصفة — يمكن تعديلها يدوياً للتجربة',
                    ),
                    onChanged: (_) => setLocal(() {}),
                  ),
                  if (costBreakdown.total > 0.0005 || liveProduct.recipe.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 4),
                      child: Text(
                        'من الوصفة: محضّر/عجنة ${costBreakdown.doughCost.toStringAsFixed(3)} د.ك · '
                        'مواد أخرى ${costBreakdown.rawCost.toStringAsFixed(3)} د.ك · '
                        'الإجمالي ${costBreakdown.total.toStringAsFixed(3)} د.ك',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                      ),
                    ),
                  if (recipeDetails.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'تفصيل مكونات الوصفة',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                          ),
                          const SizedBox(height: 4),
                          ...recipeDetails.map(
                            (row) => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${row.label} · ${row.qtyText}',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                  Text(
                                    '${row.cost.toStringAsFixed(3)} د.ك',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: liveProduct.recipe.isEmpty
                          ? null
                          : () => setLocal(() {
                                recipeDetails = recipeLineCostDetails(
                                  recipe: liveProduct.recipe,
                                  rawMaterials: rawMaterials,
                                  doughBatches: doughBatches,
                                  prepItems: prepItems,
                                );
                                _fillMaterialCostFromRecipe(
                                  materialCostCtrl: materialCostCtrl,
                                  product: liveProduct,
                                  rawMaterials: rawMaterials,
                                  doughBatches: doughBatches,
                                  prepItems: prepItems,
                                  onBreakdown: (b) => costBreakdown = b,
                                );
                              }),
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('إعادة الحساب من الوصفة'),
                    ),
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
                              'الحالي: ${liveProduct.unitPrice.toStringAsFixed(3)} د.ك',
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
                          id: liveProduct.id,
                          name: liveProduct.name,
                          unitPrice: suggestedPrice!,
                          recipe: liveProduct.recipe.map((r) => r.toJson()).toList(),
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