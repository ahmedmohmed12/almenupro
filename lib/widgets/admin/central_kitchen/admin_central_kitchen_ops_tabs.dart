import 'package:flutter/material.dart';
import '../../../models/central_kitchen.dart';
import '../../../services/api_service.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/inventory_uom.dart';
import '../inventory/inventory_theme.dart';
import 'central_kitchen_inventory_forms.dart';
import 'central_kitchen_prep_items_tool.dart';

const _ckBurgundy = AppTheme.brandMaroon;
const _ckGold = AppTheme.brandOrange;

String _isoDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class CentralKitchenInventoryTab extends StatelessWidget {
  const CentralKitchenInventoryTab({
    super.key,
    required this.state,
    required this.restaurantId,
    required this.onState,
    required this.onOpenPurchases,
  });

  final CentralKitchenState state;
  final String restaurantId;
  final ValueChanged<CentralKitchenState> onState;
  final VoidCallback onOpenPurchases;

  Future<void> _editRaw(BuildContext context, [CentralKitchenRawMaterial? raw]) async {
    await showCentralKitchenRawMaterialDialog(
      context: context,
      restaurantId: restaurantId,
      existing: raw,
      onState: onState,
    );
  }

  @override
  Widget build(BuildContext context) {
    final materials = state.rawMaterials;
    final low = materials.where((r) => r.currentQty > 0 && r.minStock > 0 && r.currentQty <= r.minStock);
    final out = materials.where((r) => r.currentQty <= 0.0005);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (state.stockAlertCount > 0)
          Card(
            color: const Color(0xFFFFEBEE),
            child: ListTile(
              title: Text('نواقص: ${low.length} قربت تخلص · ${out.length} خلصت'),
              trailing: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _ckBurgundy,
                  foregroundColor: Colors.white,
                ),
                onPressed: onOpenPurchases,
                icon: const Icon(Icons.shopping_cart_outlined, size: 18),
                label: const Text('المشتريات والموردين'),
              ),
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: () => showCentralKitchenPrepItemsPanel(
              context: context,
              restaurantId: restaurantId,
              state: state,
              onState: onState,
            ),
            icon: const Icon(Icons.soup_kitchen_outlined),
            label: const Text('المواد المحضّرة'),
          ),
        ),
        if (state.rawShortageRows.isNotEmpty) ...[
          const SizedBox(height: 8),
          Card(
            color: const Color(0xFFFFF7ED),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'توقع نواقص الخام (تحضير + تصنيع)',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  ...state.rawShortageRows.take(12).map(
                        (row) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  row.name,
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                              Text(
                                'رصيد ${row.currentQty} ${InventoryUom.labelAr(row.storageUom)} · '
                                'شراء ${row.suggestedPurchaseQty.toStringAsFixed(2)}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 8),
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            'المواد الخام (المشتريات والمخزن)',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            onPressed: () => _editRaw(context),
            style: FilledButton.styleFrom(
              backgroundColor: InventoryTheme.accent,
              foregroundColor: Colors.black87,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            icon: const Icon(Icons.add, size: 22),
            label: const Text(
              'إضافة مادة خام',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (materials.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'لا توجد مواد خام بعد. أضف أول مادة لتظهر في المحضّرات والوصفات والمشتريات.',
                    style: TextStyle(color: Color(0xFF64748B)),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => _editRaw(context),
                    style: FilledButton.styleFrom(backgroundColor: _ckBurgundy),
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة مادة خام'),
                  ),
                ],
              ),
            ),
          ),
        ...materials.map((r) {
          final depleted = r.currentQty <= 0.0005;
          final lowStock = !depleted && r.minStock > 0 && r.currentQty <= r.minStock;
          return Card(
            color: depleted
                ? const Color(0xFFFFEBEE)
                : lowStock
                    ? const Color(0xFFFFF7ED)
                    : null,
            child: ListTile(
              title: Text(r.name),
              subtitle: Text(
                '${r.category} • RAW • ${InventoryUom.labelAr(r.storageUom)} → وصفة ${InventoryUom.labelAr(r.recipeUom)} '
                '• معامل ${r.storageToRecipeFactor == r.storageToRecipeFactor.roundToDouble() ? r.storageToRecipeFactor.toStringAsFixed(0) : r.storageToRecipeFactor.toStringAsFixed(3)} '
                '• AVCO ${r.unitCost.toStringAsFixed(3)}'
                '${r.minStock > 0 ? ' • حد تنبيه ${r.minStock}' : ''}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (depleted)
                    const Text('خلصت', style: TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.w800))
                  else if (lowStock)
                    const Text('قربت تخلص', style: TextStyle(color: Color(0xFFB45309), fontWeight: FontWeight.w700)),
                  Text(
                    '${r.currentQty}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  IconButton(
                    onPressed: () => _editRaw(context, r),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                ],
              ),
            ),
          );
        }),
        if (state.prepItems.isNotEmpty) ...[
          const SizedBox(height: 20),
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              'المواد المحضّرة (مخزون مستقل)',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ),
          const SizedBox(height: 8),
          ...state.prepItems.map(
            (p) => Card(
              color: const Color(0xFFE8F5E9),
              child: ListTile(
                title: Text('${p.name} · PREP'),
                subtitle: Text(
                  'رصيد ${p.currentQty.toStringAsFixed(1)} ${InventoryUom.labelAr(p.recipeUom)} · '
                  'تكلفة ${p.costPerRecipeUom.toStringAsFixed(6)} د.ك/${InventoryUom.labelAr(p.recipeUom)} · '
                  'تركيبة مرجعية ${p.lines.length} مكوّن',
                ),
                trailing: OutlinedButton(
                  onPressed: () => showCentralKitchenPrepReproduceDialog(
                    context: context,
                    restaurantId: restaurantId,
                    state: state,
                    prep: p,
                    onState: onState,
                  ),
                  child: const Text('عجن'),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class CentralKitchenPurchasesTab extends StatelessWidget {
  const CentralKitchenPurchasesTab({
    super.key,
    required this.state,
    required this.restaurantId,
    required this.onState,
  });

  final CentralKitchenState state;
  final String restaurantId;
  final ValueChanged<CentralKitchenState> onState;

  Future<void> _supplierForm(BuildContext context, {CentralKitchenSupplier? supplier}) async {
    await showCentralKitchenSupplierFormDialog(
      context: context,
      restaurantId: restaurantId,
      existing: supplier,
      onState: onState,
    );
  }

  Future<void> _deleteSupplier(BuildContext context, CentralKitchenSupplier supplier) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المورد'),
        content: Text('حذف «${supplier.name}»؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    onState(await ApiService.instance.deleteCentralKitchenSupplier(
      restaurantId: restaurantId,
      supplierId: supplier.id,
    ));
  }

  Future<void> _purchaseInvoice(
    BuildContext context, {
    List<CentralKitchenPurchaseLineSeed>? seedLines,
  }) async {
  if (state.rawMaterials.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا توجد مواد خام لإضافتها للفاتورة')),
      );
      return;
    }
    final ok = await showCentralKitchenPurchaseInvoiceSheet(
      context: context,
      restaurantId: restaurantId,
      state: state,
      onState: onState,
      seedLines: seedLines,
    );
    if (ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم اعتماد فاتورة الشراء وتحديث المخزون والتكلفة')),
      );
    }
  }

  List<CentralKitchenRawMaterial> get _shortageMaterials => state.rawMaterials
      .where((r) => r.minStock > 0 && r.currentQty <= r.minStock)
      .toList();

  @override
  Widget build(BuildContext context) {
    final shortages = _shortageMaterials;
    final sortedPurchases = [...state.purchases];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: const Color(0xFFFFF7ED),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'النواقص الجاهزة للشراء',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  shortages.isEmpty
                      ? 'لا توجد مواد عند الحد الأدنى حالياً.'
                      : '${shortages.length} مادة تحتاج تعبئة مخزون',
                  style: const TextStyle(color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 10),
                if (shortages.isNotEmpty)
                  ...shortages.take(8).map(
                        (r) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(r.name),
                          subtitle: Text(
                            'المتوفر: ${r.currentQty.toStringAsFixed(3)} · الحد: ${r.minStock.toStringAsFixed(3)}',
                          ),
                        ),
                      ),
                const SizedBox(height: 4),
                FilledButton.icon(
                  onPressed: shortages.isEmpty
                      ? null
                      : () {
                          final seeds = shortages
                              .map(
                                (r) {
                                  final suggest =
                                      (r.minStock - r.currentQty).clamp(1.0, r.minStock * 2);
                                  return CentralKitchenPurchaseLineSeed(
                                    rawMaterialId: r.id,
                                    qty: suggest.toStringAsFixed(
                                      suggest == suggest.roundToDouble() ? 0 : 3,
                                    ),
                                    cost: r.unitCost > 0 ? r.unitCost.toStringAsFixed(3) : '0',
                                  );
                                },
                              )
                              .toList();
                          _purchaseInvoice(context, seedLines: seeds);
                        },
                  icon: const Icon(Icons.playlist_add),
                  label: const Text('إنشاء فاتورة من النواقص'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            const Expanded(
              child: Text(
                'الموردون',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ),
            FilledButton.icon(
              onPressed: () => _supplierForm(context),
              style: FilledButton.styleFrom(backgroundColor: InventoryTheme.burgundy),
              icon: const Icon(Icons.person_add_alt_1, size: 18),
              label: const Text('إضافة مورد'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (state.suppliers.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('لا يوجد موردون بعد. أضف مورداً لربط فواتير الشراء والسداد.'),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () => _supplierForm(context),
                    style: FilledButton.styleFrom(backgroundColor: InventoryTheme.burgundy),
                    icon: const Icon(Icons.person_add_alt_1),
                    label: const Text('إضافة مورد'),
                  ),
                ],
              ),
            ),
          )
        else
          ...state.suppliers.map(
            (s) {
              final due = s.remaining;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.name,
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                                if (s.phone.isNotEmpty) Text(s.phone),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'تعديل',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _supplierForm(context, supplier: s),
                          ),
                          IconButton(
                            tooltip: 'حذف',
                            icon: const Icon(Icons.delete_outline, color: Colors.red),
                            onPressed: () => _deleteSupplier(context, s),
                          ),
                        ],
                      ),
                      Text(
                        'مشتريات: ${s.purchases.toStringAsFixed(3)} · مدفوع: ${s.paid.toStringAsFixed(3)} · متبقي: ${due.toStringAsFixed(3)} د.ك',
                        style: TextStyle(
                          fontWeight: due > 0.0005 ? FontWeight.w700 : FontWeight.w500,
                          color: due > 0.0005
                              ? const Color(0xFFB45309)
                              : const Color(0xFF64748B),
                        ),
                      ),
                      if (due > 0.0005)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            onPressed: () => showCentralKitchenSupplierPaymentDialog(
                              context: context,
                              restaurantId: restaurantId,
                              supplier: s,
                              onState: onState,
                            ),
                            icon: const Icon(Icons.payments_outlined, size: 18),
                            label: const Text('تسجيل دفعة / تسوية'),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            const Expanded(
              child: Text(
                'فواتير الشراء',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ),
            FilledButton.icon(
              onPressed: () => _purchaseInvoice(context),
              icon: const Icon(Icons.receipt_long),
              label: const Text('فاتورة جديدة'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (sortedPurchases.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text('لا توجد فواتير شراء مسجّلة بعد.'),
            ),
          )
        else
          ...sortedPurchases.take(30).map((row) {
            final due = row.amountDue;
            return Card(
              child: ListTile(
                title: Text('${row.supplierName} — ${row.totalWithTax.toStringAsFixed(3)} د.ك'),
                subtitle: Text(
                  '${row.purchaseDate} · ${row.lineCount} بند · معتمدة'
                  '${due > 0.0005 ? ' · متبقي ${due.toStringAsFixed(3)} د.ك' : ''}',
                ),
                leading: const Icon(Icons.check_circle, color: Colors.green),
              ),
            );
          }),
      ],
    );
  }
}

class CentralKitchenPnLTab extends StatefulWidget {
  const CentralKitchenPnLTab({super.key, required this.restaurantId});

  final String restaurantId;

  @override
  State<CentralKitchenPnLTab> createState() => _CentralKitchenPnLTabState();
}

class _CentralKitchenPnLTabState extends State<CentralKitchenPnLTab> {
  var _preset = 'today';
  String? _customFrom;
  String? _customTo;
  CentralKitchenPnL? _pnl;
  var _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final pnl = await ApiService.instance.fetchCentralKitchenPnL(
        restaurantId: widget.restaurantId,
        preset: _preset == 'custom' ? 'today' : _preset,
        from: _preset == 'custom' ? _customFrom : null,
        to: _preset == 'custom' ? _customTo : null,
      );
      if (mounted) setState(() { _pnl = pnl; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addExpense() async {
    final title = TextEditingController();
    final amount = TextEditingController();
    var category = 'packaging';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('مصروف تشغيل'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: title, decoration: const InputDecoration(labelText: 'الوصف')),
              TextField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'المبلغ (د.ك)'),
              ),
              DropdownButtonFormField<String>(
                value: category,
                items: const [
                  DropdownMenuItem(value: 'packaging', child: Text('تغليف')),
                  DropdownMenuItem(value: 'transport', child: Text('نقل')),
                  DropdownMenuItem(value: 'labor', child: Text('عمالة')),
                  DropdownMenuItem(value: 'waste', child: Text('هالك')),
                  DropdownMenuItem(value: 'other', child: Text('أخرى')),
                ],
                onChanged: (v) => setLocal(() => category = v ?? category),
                decoration: const InputDecoration(labelText: 'التصنيف'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final amt = double.tryParse(amount.text.replaceAll(',', '.'));
    if (amt == null || amt <= 0 || title.text.trim().isEmpty) return;
    await ApiService.instance.addCentralKitchenExpense(
      restaurantId: widget.restaurantId,
      title: title.text.trim(),
      amount: amt,
      category: category,
    );
    await _load();
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final from = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(2020),
      lastDate: now,
    );
    if (from == null || !mounted) return;
    final to = await showDatePicker(
      context: context,
      initialDate: from,
      firstDate: from,
      lastDate: now,
    );
    if (to == null) return;
    setState(() {
      _preset = 'custom';
      _customFrom = _isoDate(from);
      _customTo = _isoDate(to);
    });
    await _load();
  }

  Widget _metric(String label, double value, {bool highlight = false}) {
    return Card(
      color: highlight
          ? (value >= 0 ? _ckGold.withValues(alpha: 0.12) : const Color(0xFFFFEBEE))
          : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: _ckBurgundy.withValues(alpha: 0.12)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: _ckBurgundy, fontWeight: FontWeight.w700)),
            Text(
              '${value.toStringAsFixed(3)} د.ك',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 18,
                color: highlight
                    ? (value >= 0 ? _ckBurgundy : const Color(0xFFB91C1C))
                    : const Color(0xFF1E293B),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('اليوم'),
              selected: _preset == 'today',
              selectedColor: _ckGold.withValues(alpha: 0.45),
              onSelected: (_) { setState(() => _preset = 'today'); _load(); },
            ),
            ChoiceChip(
              label: const Text('الأسبوع'),
              selected: _preset == 'week',
              selectedColor: _ckGold.withValues(alpha: 0.45),
              onSelected: (_) { setState(() => _preset = 'week'); _load(); },
            ),
            ChoiceChip(
              label: const Text('الشهر'),
              selected: _preset == 'month',
              selectedColor: _ckGold.withValues(alpha: 0.45),
              onSelected: (_) { setState(() => _preset = 'month'); _load(); },
            ),
            ChoiceChip(
              label: Text(
                _preset == 'custom' && _customFrom != null
                    ? 'مخصص: $_customFrom → $_customTo'
                    : 'فترة مخصصة',
              ),
              selected: _preset == 'custom',
              selectedColor: _ckGold.withValues(alpha: 0.45),
              onSelected: (_) => _pickCustomRange(),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _ckBurgundy),
              onPressed: _addExpense,
              icon: const Icon(Icons.add),
              label: const Text('مصروف / هالك'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_loading) const LinearProgressIndicator(color: _ckGold)
        else if (_pnl == null)
          const Text('تعذر تحميل الأرباح والخسائر')
        else ...[
          _metric('إيراد صرف الفروع', _pnl!.revenue),
          _metric('تكلفة الخامات (COGS)', _pnl!.cogs),
          _metric('مصاريف المطبخ المركزي', _pnl!.expenses),
          _metric('مستحق للموردين (حالي)', _pnl!.supplierDue),
          _metric('صافي الربح / الخسارة', _pnl!.net, highlight: true),
          Card(
            color: _ckBurgundy,
            child: ListTile(
              title: const Text('هامش الربح', style: TextStyle(color: Colors.white)),
              trailing: Text(
                '${_pnl!.marginPct.toStringAsFixed(1)}%',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 22,
                  color: _ckGold,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}