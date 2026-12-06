import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/central_kitchen.dart';
import '../../services/admin_auth_service.dart';
import '../../services/api_service.dart';
import '../../services/pos_print_service.dart';
import '../../services/super_admin_scope_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/inventory_uom.dart';
import 'admin_breakpoints.dart';
import 'admin_responsive_layout.dart';
import 'central_kitchen/admin_central_kitchen_ops_tabs.dart';
import 'central_kitchen/central_kitchen_dough_batch_tool.dart';
import 'central_kitchen/central_kitchen_selling_price_advisor.dart';

class _CkRecipeDraft {
  _CkRecipeDraft({
    required this.componentKey,
    required this.qty,
    this.consumptionUom = 'g',
  });

  /// `raw:<id>` أو `prep:<id>`
  String componentKey;
  String consumptionUom;
  final TextEditingController qty;

  bool get isPrep => componentKey.startsWith('prep:');
  String get id => componentKey.contains(':') ? componentKey.split(':').last : componentKey;
}

class AdminCentralKitchenPanel extends StatefulWidget {
  const AdminCentralKitchenPanel({super.key});

  @override
  State<AdminCentralKitchenPanel> createState() =>
      _AdminCentralKitchenPanelState();
}

class _AdminCentralKitchenPanelState extends State<AdminCentralKitchenPanel>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  var _loading = true;
  String? _error;
  CentralKitchenState? _state;

  String? _dispatchBranchId;
  final List<_DispatchDraftLine> _draftLines = [];
  var _savingDispatch = false;

  String get _restaurantId {
    if (AdminAuthService.instance.isRestaurantAdmin) {
      return AdminAuthService.instance.restaurantId ??
          ApiService.defaultRestaurantId;
    }
    return SuperAdminScopeService.instance.effectiveRestaurantId;
  }

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 7, vsync: this);
    SuperAdminScopeService.instance.addListener(_onScopeChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    SuperAdminScopeService.instance.removeListener(_onScopeChanged);
    _tabs.dispose();
    super.dispose();
  }

  void _onScopeChanged() => _load();

  Future<void> _load() async {
    if (AdminAuthService.instance.isSuperAdmin &&
        !SuperAdminScopeService.instance.hasSelection) {
      setState(() {
        _loading = false;
        _error = null;
        _state = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final state = await ApiService.instance.fetchCentralKitchenState(
        restaurantId: _restaurantId,
      );
      if (!mounted) return;
      setState(() {
        _state = state;
        _loading = false;
        _dispatchBranchId ??=
            state.branches.isNotEmpty ? state.branches.first.id : null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _applyState(CentralKitchenState state) {
    setState(() => _state = state);
  }

  Future<void> _editProduct([CentralKitchenProduct? product]) async {
    final nameCtrl = TextEditingController(text: product?.name ?? '');
    final priceCtrl = TextEditingController(
      text: product != null ? product.unitPrice.toStringAsFixed(3) : '',
    );
    final raws = _state?.rawMaterials ?? const [];
    final preps = _state?.prepItems ?? const [];
    final prepByDough = {
      for (final p in preps)
        if (p.doughBatchId != null && p.doughBatchId!.isNotEmpty) p.doughBatchId!: p,
    };
    final recipeLines = <_CkRecipeDraft>[];
    for (final r in product?.recipe ?? const <CentralKitchenRecipeLine>[]) {
      if (r.isPrep) {
        recipeLines.add(
          _CkRecipeDraft(
            componentKey: 'prep:${r.prepItemId}',
            consumptionUom: r.consumptionUom ?? 'g',
            qty: TextEditingController(text: r.qtyPerUnit.toString()),
          ),
        );
        continue;
      }
      if (r.isDough && r.doughBatchId != null) {
        final prep = prepByDough[r.doughBatchId];
        if (prep != null) {
          recipeLines.add(
            _CkRecipeDraft(
              componentKey: 'prep:${prep.id}',
              consumptionUom: 'g',
              qty: TextEditingController(text: r.qtyPerUnit.toString()),
            ),
          );
        }
        continue;
      }
      if (r.rawMaterialId.isNotEmpty) {
        recipeLines.add(
          _CkRecipeDraft(
            componentKey: 'raw:${r.rawMaterialId}',
            qty: TextEditingController(text: r.qtyPerUnit.toString()),
          ),
        );
      }
    }
    if (recipeLines.isEmpty && (raws.isNotEmpty || preps.isNotEmpty)) {
      if (raws.isNotEmpty) {
        recipeLines.add(
          _CkRecipeDraft(
            componentKey: 'raw:${raws.first.id}',
            qty: TextEditingController(text: '1'),
          ),
        );
      } else {
        recipeLines.add(
          _CkRecipeDraft(
            componentKey: 'prep:${preps.first.id}',
            qty: TextEditingController(text: '1'),
          ),
        );
      }
    }

    double recipeUnitCost(List<_CkRecipeDraft> lines) {
      var total = 0.0;
      for (final line in lines) {
        final q = double.tryParse(line.qty.text.replaceAll(',', '.')) ?? 0;
        if (q <= 0) continue;
        if (line.isPrep) {
          CentralKitchenPrepItem? prep;
          for (final p in preps) {
            if (p.id == line.id) {
              prep = p;
              break;
            }
          }
          if (prep == null) continue;
          total += prep.lineCost(q, line.consumptionUom);
          continue;
        }
        CentralKitchenRawMaterial? raw;
        for (final r in raws) {
          if (r.id == line.id) {
            raw = r;
            break;
          }
        }
        if (raw == null) continue;
        total += q * raw.unitCostPerRecipeUom;
      }
      return total;
    }

    final componentOptions = [
      ...preps.map(
        (p) => MapEntry(
          'prep:${p.id}',
          'محضّر: ${p.name}',
        ),
      ),
      ...raws.map((r) => MapEntry('raw:${r.id}', r.name)),
    ];

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final unitCostPreview = recipeUnitCost(recipeLines);
          final pricePreview = double.tryParse(priceCtrl.text.replaceAll(',', '.')) ?? 0;
          final marginPreview = pricePreview > 0
              ? ((pricePreview - unitCostPreview) / pricePreview) * 100
              : 0.0;

          return AlertDialog(
          title: Text(product == null ? 'منتج جديد' : 'تعديل المنتج'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'اسم المنتج'),
                  ),
                  TextField(
                    controller: priceCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'سعر الصرف للفرع (د.ك)'),
                    onChanged: (_) => setLocal(() {}),
                  ),
                  const SizedBox(height: 8),
                  const Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text('مكونات الوصفة (للوحدة)', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  ...recipeLines.asMap().entries.map((entry) {
                    final index = entry.key;
                    final line = entry.value;
                    CentralKitchenRawMaterial? selectedRaw;
                    CentralKitchenPrepItem? selectedPrep;
                    if (line.isPrep) {
                      for (final p in preps) {
                        if (p.id == line.id) {
                          selectedPrep = p;
                          break;
                        }
                      }
                    } else {
                      for (final r in raws) {
                        if (r.id == line.id) {
                          selectedRaw = r;
                          break;
                        }
                      }
                    }
                    final uomChoices = selectedPrep != null
                        ? CentralKitchenPrepItem.consumptionUomChoices(selectedPrep.recipeUom)
                        : null;
                    final uomLabel = selectedPrep != null
                        ? InventoryUom.labelAr(
                            uomChoices!.contains(line.consumptionUom)
                                ? line.consumptionUom
                                : uomChoices.first,
                          )
                        : selectedRaw != null
                            ? InventoryUom.labelAr(selectedRaw.recipeUom)
                            : 'وحدة';
                    final keyValid = componentOptions.any((e) => e.key == line.componentKey);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<String>(
                              value: keyValid ? line.componentKey : null,
                              items: componentOptions
                                  .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                                  .toList(),
                              onChanged: componentOptions.isEmpty
                                  ? null
                                  : (v) {
                                      if (v == null) return;
                                      setLocal(() {
                                        line.componentKey = v;
                                        if (v.startsWith('prep:')) {
                                          for (final p in preps) {
                                            if ('prep:${p.id}' == v) {
                                              final choices = CentralKitchenPrepItem
                                                  .consumptionUomChoices(p.recipeUom);
                                              line.consumptionUom = choices.first;
                                              break;
                                            }
                                          }
                                        }
                                      });
                                    },
                              decoration: const InputDecoration(labelText: 'مكون الصنف'),
                            ),
                          ),
                          if (selectedPrep != null) ...[
                            const SizedBox(width: 6),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                value: uomChoices!.contains(line.consumptionUom)
                                    ? line.consumptionUom
                                    : uomChoices.first,
                                items: uomChoices
                                    .map(
                                      (u) => DropdownMenuItem(
                                        value: u,
                                        child: Text(InventoryUom.labelAr(u)),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) {
                                  if (v == null) return;
                                  setLocal(() => line.consumptionUom = v);
                                },
                                decoration: const InputDecoration(labelText: 'وحدة'),
                              ),
                            ),
                          ],
                          const SizedBox(width: 6),
                          Expanded(
                            child: TextField(
                              controller: line.qty,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: InputDecoration(labelText: 'كمية / $uomLabel'),
                              onChanged: (_) => setLocal(() {}),
                            ),
                          ),
                          IconButton(
                            tooltip: 'حذف المكون',
                            onPressed: () => setLocal(() {
                              line.qty.dispose();
                              recipeLines.removeAt(index);
                            }),
                            icon: const Icon(Icons.delete_outline, color: Colors.red),
                          ),
                        ],
                      ),
                    );
                  }),
                  if (recipeLines.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 8),
                      child: Text(
                        'تكلفة الوحدة: ${unitCostPreview.toStringAsFixed(3)} د.ك · '
                        'هامش: ${marginPreview.toStringAsFixed(1)}%',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ),
                  TextButton.icon(
                    onPressed: componentOptions.isEmpty
                        ? null
                        : () => setLocal(() {
                              final first = componentOptions.first;
                              recipeLines.add(
                                _CkRecipeDraft(
                                  componentKey: first.key,
                                  consumptionUom: first.key.startsWith('prep:')
                                      ? CentralKitchenPrepItem.consumptionUomChoices(
                                          preps
                                              .firstWhere((p) => 'prep:${p.id}' == first.key)
                                              .recipeUom,
                                        ).first
                                      : 'g',
                                  qty: TextEditingController(text: '1'),
                                ),
                              );
                            }),
                    icon: const Icon(Icons.add),
                    label: const Text('مكون'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
          ],
        );
        },
      ),
    );
    if (ok != true) return;
    final price = double.tryParse(priceCtrl.text.replaceAll(',', '.'));
    if (price == null || price <= 0) return;
    final legacyDough = product?.recipe.where((r) => r.isDough && !r.isPrep).toList() ?? const [];
    final recipe = <Map<String, dynamic>>[];
    for (final line in recipeLines) {
      final q = double.tryParse(line.qty.text.replaceAll(',', '.')) ?? 0;
      if (q <= 0) continue;
      if (line.isPrep) {
        CentralKitchenPrepItem? prep;
        for (final p in preps) {
          if (p.id == line.id) {
            prep = p;
            break;
          }
        }
        recipe.add({
          'prepItemId': line.id,
          if (prep != null) 'prepItemName': prep.name,
          'qtyPerUnit': q,
          'consumptionUom': line.consumptionUom,
        });
      } else {
        recipe.add({'rawMaterialId': line.id, 'qtyPerUnit': q});
      }
    }
    for (final d in legacyDough) {
      final mapped = prepByDough[d.doughBatchId];
      final already = mapped != null && recipe.any((row) => row['prepItemId'] == mapped.id);
      if (!already) recipe.add(d.toJson());
    }
    final state = await ApiService.instance.saveCentralKitchenProduct(
      restaurantId: _restaurantId,
      id: product?.id,
      name: nameCtrl.text.trim(),
      unitPrice: price,
      recipe: recipe,
    );
    if (mounted) _applyState(state);
  }

  void _openPurchasesTab() {
    if (_tabs.length > 6) _tabs.animateTo(6);
  }

  Future<void> _deleteProduct(CentralKitchenProduct product) async {
    final state = await ApiService.instance.deleteCentralKitchenProduct(
      restaurantId: _restaurantId,
      productId: product.id,
    );
    if (mounted) _applyState(state);
  }

  Future<void> _editBranch([CentralKitchenBranch? branch]) async {
    final nameCtrl = TextEditingController(text: branch?.name ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(branch == null ? 'فرع جديد' : 'تعديل الفرع'),
        content: TextField(
          controller: nameCtrl,
          decoration: const InputDecoration(labelText: 'اسم الفرع'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final state = await ApiService.instance.saveCentralKitchenBranch(
      restaurantId: _restaurantId,
      id: branch?.id,
      name: nameCtrl.text.trim(),
    );
    if (mounted) _applyState(state);
  }

  Future<void> _deleteBranch(CentralKitchenBranch branch) async {
    try {
      final state = await ApiService.instance.deleteCentralKitchenBranch(
        restaurantId: _restaurantId,
        branchId: branch.id,
      );
      if (mounted) _applyState(state);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  void _addDraftLine() {
    final products = _state?.products ?? const [];
    if (products.isEmpty) return;
    setState(() {
      _draftLines.add(_DispatchDraftLine(productId: products.first.id, qty: 1));
    });
  }

  double get _draftTotal {
    var sum = 0.0;
    for (final line in _draftLines) {
      CentralKitchenProduct? product;
      for (final candidate in _state?.products ?? const <CentralKitchenProduct>[]) {
        if (candidate.id == line.productId) {
          product = candidate;
          break;
        }
      }
      if (product == null) continue;
      final price = line.unitPrice ?? product.unitPrice;
      sum += price * line.qty;
    }
    return sum;
  }

  Future<void> _saveDispatch() async {
    if (_dispatchBranchId == null || _draftLines.isEmpty) return;
    setState(() => _savingDispatch = true);
    try {
      final lines = _draftLines.map((line) {
        final product = _state!.products.firstWhere((p) => p.id == line.productId);
        return {
          'productId': line.productId,
          'quantity': line.qty,
          'unitPrice': line.unitPrice ?? product.unitPrice,
        };
      }).toList();
      final result = await ApiService.instance.createCentralKitchenDispatch(
        restaurantId: _restaurantId,
        branchId: _dispatchBranchId!,
        lines: lines,
      );
      if (!mounted) return;
      _applyState(result.state);
      setState(() {
        _draftLines.clear();
        _savingDispatch = false;
      });
      await _printDispatch(result.dispatch);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم حفظ ${result.dispatch.invoiceNo} — COGS ${result.dispatch.cogsTotal.toStringAsFixed(3)} د.ك (خصم من المخزن)',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _savingDispatch = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  String get _dispatchInvoiceAccountName {
    if (AdminAuthService.instance.isSuperAdmin) {
      return SuperAdminScopeService.instance.selectedRestaurantName?.trim() ??
          AdminAuthService.instance.restaurantName?.trim() ??
          'الحساب النشط';
    }
    return AdminAuthService.instance.restaurantName?.trim() ?? 'الحساب النشط';
  }

  String _formatDispatchDate(String raw) {
    final parsed = DateTime.tryParse(raw.trim());
    if (parsed == null) return raw;
    final local = parsed.toLocal();
    final y = local.year;
    final mo = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '$y/$mo/$d — $h:$m';
  }

  Future<void> _printDispatch(CentralKitchenDispatch dispatch) async {
    final accountName = _dispatchInvoiceAccountName;
    final dateLabel = _formatDispatchDate(dispatch.createdAt);
    final rows = dispatch.lines
        .map(
          (line) =>
              '<tr>'
              '<td>${line.productName}</td>'
              '<td class="num">${line.quantity}</td>'
              '<td class="num">${line.unitPrice.toStringAsFixed(3)}</td>'
              '<td class="num">${line.lineTotal.toStringAsFixed(3)}</td>'
              '</tr>',
        )
        .join();
    final total = dispatch.total.toStringAsFixed(3);
    final html = '''
<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="UTF-8">
  <title>فاتورة صرف</title>
  <style>
    * { box-sizing: border-box; }
    body {
      margin: 0;
      padding: 8px;
      color: #111;
      font-family: Tahoma, Arial, sans-serif;
      font-size: 12px;
      line-height: 1.45;
    }
    .receipt { width: 80mm; max-width: 100%; margin: 0 auto; }
    .title {
      margin: 0 0 6px;
      text-align: center;
      font-size: 17px;
      font-weight: 800;
      letter-spacing: 0.02em;
    }
    .company {
      margin: 0 0 12px;
      text-align: center;
      font-size: 13px;
      font-weight: 700;
    }
    .meta { margin-bottom: 10px; }
    .meta-row {
      display: flex;
      justify-content: space-between;
      gap: 8px;
      margin: 3px 0;
    }
  .meta-label { color: #444; font-weight: 600; }
    table { width: 100%; border-collapse: collapse; margin-top: 4px; }
    th, td {
      padding: 5px 3px;
      text-align: right;
      vertical-align: top;
      border-bottom: 1px solid #ddd;
    }
    th {
      font-size: 11px;
      font-weight: 800;
      border-bottom: 2px solid #000;
    }
    td.num { text-align: center; white-space: nowrap; }
    .total-row {
      display: flex;
      justify-content: space-between;
      gap: 12px;
      margin-top: 12px;
      padding-top: 8px;
      border-top: 2px solid #000;
      font-size: 14px;
      font-weight: 800;
    }
    @media print {
      html, body {
        width: 80mm !important;
        max-width: 80mm !important;
        margin: 0 !important;
        padding: 3mm 4mm !important;
        background: #fff !important;
      }
      @page { size: 80mm auto; margin: 2mm; }
    }
  </style>
</head>
<body>
  <div class="receipt">
    <h1 class="title">فاتورة صرف</h1>
    <div class="company">$accountName</div>
    <div class="meta">
      <div class="meta-row"><span class="meta-label">رقم الفاتورة</span><span>${dispatch.invoiceNo}</span></div>
      <div class="meta-row"><span class="meta-label">الفرع المستلم</span><span>${dispatch.branchName}</span></div>
      <div class="meta-row"><span class="meta-label">التاريخ</span><span>$dateLabel</span></div>
    </div>
    <table>
      <thead>
        <tr>
          <th>الصنف</th>
          <th>الكمية</th>
          <th>السعر</th>
          <th>الإجمالي</th>
        </tr>
      </thead>
      <tbody>
        $rows
      </tbody>
    </table>
    <div class="total-row">
      <span>الإجمالي</span>
      <span>$total د.ك</span>
    </div>
  </div>
</body>
</html>''';
    await printPosReceiptHtml(html, zeroClick: true);
  }

  Future<void> _settle({String? branchId, bool all = false}) async {
    final branches = _state?.branches ?? const [];
    CentralKitchenBranch? branch;
    if (!all && branchId != null) {
      for (final row in branches) {
        if (row.id == branchId) {
          branch = row;
          break;
        }
      }
    }
    final openBefore = all ? (_state?.openTotal ?? 0) : (branch?.openBalance ?? 0);
    if (openBefore <= 0.0005) return;

    final noteCtrl = TextEditingController();
    final paymentCtrl = TextEditingController();
    var fullSettlement = true;

    double? parsePayment() {
      final raw = paymentCtrl.text.trim().replaceAll(',', '.');
      if (raw.isEmpty) return null;
      return double.tryParse(raw);
    }

    final result = await showDialog<({bool ok, bool full, double? payment})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final parsedPayment = parsePayment();
          final paidPreview = fullSettlement
              ? openBefore
              : (parsedPayment ?? 0).clamp(0.0, openBefore);
          final remaining = (openBefore - paidPreview).clamp(0.0, openBefore);
          final exceedsOpen =
              !fullSettlement &&
              parsedPayment != null &&
              parsedPayment > openBefore + 0.0005;
          final paymentValid = fullSettlement ||
              (parsedPayment != null &&
                  parsedPayment > 0.0005 &&
                  !exceedsOpen);

          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: Text(all ? 'تصفية جميع الفروع' : 'سداد / تصفية رصيد الفرع'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (branch != null) ...[
                      Text(
                        branch.name,
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                    ],
                    Text(
                      'الرصيد المفتوح الحالي: ${openBefore.toStringAsFixed(3)} د.ك',
                      textDirection: TextDirection.rtl,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    RadioGroup<bool>(
                      groupValue: fullSettlement,
                      onChanged: (value) {
                        if (value == null) return;
                        setLocal(() => fullSettlement = value);
                      },
                      child: Column(
                        children: [
                          RadioListTile<bool>(
                            contentPadding: EdgeInsets.zero,
                            value: true,
                            title: const Text(
                              'تصفية كاملة (إغلاق الحساب وتصفير الرصيد)',
                              textDirection: TextDirection.rtl,
                            ),
                          ),
                          RadioListTile<bool>(
                            contentPadding: EdgeInsets.zero,
                            value: false,
                            title: const Text(
                              'دفعة جزئية',
                              textDirection: TextDirection.rtl,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!fullSettlement) ...[
                      const SizedBox(height: 4),
                      TextField(
                        controller: paymentCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                        ],
                        decoration: InputDecoration(
                          labelText: 'مبلغ الدفعة (د.ك)',
                          hintText: 'أقصى ${openBefore.toStringAsFixed(3)}',
                          errorText: exceedsOpen
                              ? 'المبلغ أكبر من الرصيد المفتوح'
                              : null,
                        ),
                        onChanged: (_) => setLocal(() {}),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'المبلغ في هذه الدفعة: ${paidPreview.toStringAsFixed(3)} د.ك',
                        textDirection: TextDirection.rtl,
                      ),
                      Text(
                        'المتبقي بعد الدفعة: ${remaining.toStringAsFixed(3)} د.ك',
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontWeight: remaining > 0.0005
                              ? FontWeight.w800
                              : FontWeight.w500,
                          color: remaining > 0.0005
                              ? const Color(0xFFB45309)
                              : const Color(0xFF64748B),
                        ),
                      ),
                      if (all)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'يُوزَّع المبلغ على الفرق ذات الرصيد حسب نسبة كل فرع.',
                            textDirection: TextDirection.rtl,
                            style: const TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteCtrl,
                      decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)'),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, (ok: false, full: true, payment: null)),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: paymentValid
                      ? () {
                          final payment =
                              fullSettlement ? null : parsePayment();
                          Navigator.pop(
                            ctx,
                            (
                              ok: true,
                              full: fullSettlement,
                              payment: payment,
                            ),
                          );
                        }
                      : null,
                  child: Text(
                    fullSettlement ? 'تأكيد التصفية الكاملة' : 'تسجيل الدفعة',
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (result == null || !result.ok) return;
    try {
      final state = await ApiService.instance.settleCentralKitchenBalances(
        restaurantId: _restaurantId,
        branchId: branchId,
        all: all,
        fullSettlement: result.full,
        paymentAmount: result.payment,
        note: noteCtrl.text.trim(),
      );
      if (mounted) _applyState(state);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Widget _arabicText(
    String text, {
    TextStyle? style,
    TextAlign textAlign = TextAlign.start,
    int? maxLines,
  }) {
    return Text(
      text,
      textDirection: TextDirection.rtl,
      textAlign: textAlign,
      softWrap: true,
      overflow: TextOverflow.clip,
      maxLines: maxLines,
      style: style,
    );
  }

  Widget _cardCopyActionRow({
    required String title,
    String? subtitle,
    required Widget action,
  }) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final stackActions = constraints.maxWidth < 460;
            final copy = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _arabicText(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    height: 1.35,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  _arabicText(
                    subtitle,
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            );
            if (stackActions) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  copy,
                  const SizedBox(height: 10),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: action,
                  ),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: copy),
                const SizedBox(width: 12),
                action,
              ],
            );
          },
        ),
      ),
    );
  }

  Tab _rtlTab(String label) {
    return Tab(
      height: 44,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: _arabicText(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (AdminAuthService.instance.isSuperAdmin &&
        !SuperAdminScopeService.instance.hasSelection) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: const Center(
          child: Text(
            'اختر مطعماً من القائمة أعلاه أولاً',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AdminResponsivePage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdminSectionHeader(
            icon: Icons.soup_kitchen_outlined,
            title: 'المطبخ المركزي وتوزيع الفروع',
            subtitle: 'صرف مباشر على رصيد الفرع بدون تأكيد استلام',
            actions: [
              IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!))
                    : Column(
                        children: [
                          Material(
                            color: Colors.white,
                            child: TabBar(
                              controller: _tabs,
                              labelColor: AppTheme.brandMaroon,
                              unselectedLabelColor: const Color(0xFF64748B),
                              indicatorColor: AppTheme.brandOrange,
                              isScrollable: true,
                              tabAlignment: TabAlignment.start,
                              tabs: [
                                _rtlTab('الأرباح والخسائر'),
                                _rtlTab('فاتورة صرف'),
                                _rtlTab('التصفية والأرصدة'),
                                _rtlTab('المنتجات والأسعار'),
                                _rtlTab('الفروع'),
                                _rtlTab('المخزن والمواد الخام'),
                                _rtlTab('المشتريات والموردين'),
                              ],
                            ),
                          ),
                          Expanded(
                            child: TabBarView(
                              controller: _tabs,
                              children: [
                                CentralKitchenPnLTab(restaurantId: _restaurantId),
                                _dispatchTab(),
                                _settlementTab(),
                                _productsTab(),
                                _branchesTab(),
                                CentralKitchenInventoryTab(
                                  state: _state!,
                                  restaurantId: _restaurantId,
                                  onState: _applyState,
                                  onOpenPurchases: _openPurchasesTab,
                                ),
                                CentralKitchenPurchasesTab(
                                  state: _state!,
                                  restaurantId: _restaurantId,
                                  onState: _applyState,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
          ),
        ],
      ),
    ),
    );
  }

  Widget _productsTab() {
    final products = _state?.products ?? const [];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => _editProduct(),
              icon: const Icon(Icons.add),
              label: const Text('منتج جديد'),
            ),
            OutlinedButton.icon(
              onPressed: _state == null
                  ? null
                  : () => showCentralKitchenDoughBatchTool(
                        context: context,
                        restaurantId: _restaurantId,
                        state: _state!,
                        onState: _applyState,
                      ),
              icon: const Icon(Icons.bakery_dining_outlined),
              label: const Text('تجميع العجنة'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...products.map(
          (product) => _cardCopyActionRow(
            title: product.name,
            subtitle:
                'صرف ${product.unitPrice.toStringAsFixed(3)} د.ك · تكلفة ${product.unitCost.toStringAsFixed(3)} · هامش ${product.marginPct.toStringAsFixed(1)}%',
            action: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'مستشار سعر البيع',
                  onPressed: () => showCentralKitchenSellingPriceAdvisor(
                    context: context,
                    restaurantId: _restaurantId,
                    product: product,
                    kitchenState: _state,
                    onState: _applyState,
                  ),
                  icon: const Icon(Icons.price_check_outlined),
                ),
                IconButton(
                  onPressed: () => _editProduct(product),
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  onPressed: () => _deleteProduct(product),
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _branchesTab() {
    final branches = _state?.branches ?? const [];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            onPressed: () => _editBranch(),
            icon: const Icon(Icons.add),
            label: const Text('فرع جديد'),
          ),
        ),
        const SizedBox(height: 12),
        ...branches.map(
          (branch) => _cardCopyActionRow(
            title: branch.name,
            subtitle: 'رصيد مفتوح: ${branch.openBalance.toStringAsFixed(3)} د.ك',
            action: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  onPressed: () => _editBranch(branch),
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  onPressed: () => _deleteBranch(branch),
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _dispatchTab() {
    final products = _state?.products ?? const [];
    final branches = _state?.branches ?? const [];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DropdownButtonFormField<String>(
          value: _dispatchBranchId,
          decoration: const InputDecoration(labelText: 'الفرع المستهدف'),
          items: branches
              .map((b) => DropdownMenuItem(value: b.id, child: Text(b.name)))
              .toList(),
          onChanged: (value) => setState(() => _dispatchBranchId = value),
        ),
        const SizedBox(height: 12),
        ..._draftLines.asMap().entries.map((entry) {
          final index = entry.key;
          final line = entry.value;
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<String>(
                      value: line.productId,
                      items: products
                          .map((p) => DropdownMenuItem(value: p.id, child: Text(p.name)))
                          .toList(),
                      onChanged: (id) {
                        if (id == null) return;
                        setState(() => line.productId = id);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      initialValue: '${line.qty}',
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(labelText: 'كمية'),
                      onChanged: (v) =>
                          setState(() => line.qty = int.tryParse(v) ?? 1),
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() => _draftLines.removeAt(index)),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
          );
        }),
        OutlinedButton.icon(
          onPressed: products.isEmpty ? null : _addDraftLine,
          icon: const Icon(Icons.add),
          label: const Text('إضافة صنف'),
        ),
        const SizedBox(height: 16),
        Text(
          'إجمالي الفاتورة: ${_draftTotal.toStringAsFixed(3)} د.ك',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _savingDispatch || _draftLines.isEmpty
              ? null
              : _saveDispatch,
          icon: _savingDispatch
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.print),
          label: const Text('حفظ وطباعة فاتورة الصرف'),
        ),
      ],
    );
  }

  Widget _branchSettlementCard(CentralKitchenBranch branch) {
    final balance = branch.openBalance;
    final hasOpen = balance > 0.0005;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _arabicText(
              branch.name,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 16,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 6),
            _arabicText(
              hasOpen
                  ? 'رصيد مفتوح حالي: ${balance.toStringAsFixed(3)} د.ك'
                  : 'لا يوجد رصيد مفتوح — الدورة الحالية مغلقة',
              style: TextStyle(
                color: hasOpen ? const Color(0xFFB45309) : const Color(0xFF64748B),
                fontSize: 13,
                fontWeight: hasOpen ? FontWeight.w700 : FontWeight.w500,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.icon(
                onPressed: hasOpen ? () => _settle(branchId: branch.id) : null,
                icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
                label: Text(
                  hasOpen ? 'سداد دفعة / تصفية هذا الفرع' : 'لا يوجد رصيد للتصفية',
                  textDirection: TextDirection.rtl,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _settlementTab() {
    final branches = _state?.branches ?? const [];
    final openTotal = _state?.openTotal ?? 0;
    final canSettleAll = openTotal > 0.0005;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: const Color(0xFFFFF7ED),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _arabicText(
              'إجمالي الأرصدة المفتوحة (كل الفروع): ${openTotal.toStringAsFixed(3)} د.ك',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ),
        ),
        const SizedBox(height: 16),
        _arabicText(
          'أرصدة الفروع (${branches.length})',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
        const SizedBox(height: 10),
        if (branches.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: _arabicText(
                'لا توجد فروع مسجّلة. أضف الفروع من تبويب «الفروع» ثم ارجع هنا لتصفية كل فرع على حدة.',
                style: const TextStyle(color: Color(0xFF64748B), height: 1.4),
              ),
            ),
          )
        else
          ...branches.map(_branchSettlementCard),
        if (branches.isNotEmpty) ...[
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: canSettleAll ? () => _settle(all: true) : null,
              icon: const Icon(Icons.done_all, size: 18),
              label: const Text(
                'تصفية جميع الفروع دفعة واحدة',
                textDirection: TextDirection.rtl,
              ),
            ),
          ),
        ],
        const SizedBox(height: 24),
        _arabicText(
          'آخر عمليات التصفية',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const SizedBox(height: 8),
        ...(_state?.settlements.take(20).map(
              (row) => Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _arabicText(
                        row.branchName,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      _arabicText(
                        row.isPartial
                            ? 'دفعة جزئية: ${row.paidAmount.toStringAsFixed(3)} د.ك'
                                ' — متبقي: ${row.remainingBalance.toStringAsFixed(3)} د.ك'
                            : 'تصفية كاملة: ${row.amount.toStringAsFixed(3)} د.ك',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (row.previousBalance > 0 && row.isPartial) ...[
                        const SizedBox(height: 2),
                        _arabicText(
                          'كان الرصيد قبل الدفعة: ${row.previousBalance.toStringAsFixed(3)} د.ك',
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 12,
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      _arabicText(
                        row.closedAt,
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ) ??
            []),
      ],
    );
  }
}

class _DispatchDraftLine {
  _DispatchDraftLine({required this.productId, required this.qty});

  String productId;
  int qty;
  double? unitPrice;
}