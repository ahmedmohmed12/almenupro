import 'package:flutter/material.dart';
import '../../../models/central_kitchen.dart';
import '../../../services/api_service.dart';
import '../../../theme/app_theme.dart';

const _ckBurgundy = AppTheme.brandMaroon;
const _ckGold = AppTheme.brandOrange;

String _isoDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class _PurchaseLineDraft {
  _PurchaseLineDraft(this.rawId, this.qty, this.cost);
  String? rawId;
  final TextEditingController qty;
  final TextEditingController cost;
}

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
    final name = TextEditingController(text: raw?.name ?? '');
    final unit = TextEditingController(text: raw?.unit ?? 'كجم');
    final qty = TextEditingController(text: raw?.currentQty.toString() ?? '0');
    final cost = TextEditingController(text: raw?.unitCost.toStringAsFixed(3) ?? '0');
    final min = TextEditingController(text: raw?.minStock.toString() ?? '0');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(raw == null ? 'مادة خام جديدة' : 'تعديل مادة خام'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم')),
              TextField(controller: unit, decoration: const InputDecoration(labelText: 'الوحدة')),
              TextField(
                controller: qty,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'الرصيد الحالي'),
              ),
              TextField(
                controller: cost,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'تكلفة الوحدة (د.ك)'),
              ),
              TextField(
                controller: min,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'الحد الأدنى / التنبيه'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final next = await ApiService.instance.saveCentralKitchenRawMaterial(
      restaurantId: restaurantId,
      id: raw?.id,
      name: name.text.trim(),
      unit: unit.text.trim(),
      currentQty: double.tryParse(qty.text.replaceAll(',', '.')) ?? 0,
      unitCost: double.tryParse(cost.text.replaceAll(',', '.')) ?? 0,
      minStock: double.tryParse(min.text.replaceAll(',', '.')) ?? 0,
    );
    onState(next);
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
          child: FilledButton.icon(
            onPressed: () => _editRaw(context),
            icon: const Icon(Icons.add),
            label: const Text('مادة خام'),
          ),
        ),
        const SizedBox(height: 12),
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
                'رصيد ${r.currentQty} ${r.unit} · تكلفة ${r.unitCost.toStringAsFixed(3)} د.ك · حد ${r.minStock}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (depleted)
                    const Text('خلصت', style: TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.w800))
                  else if (lowStock)
                    const Text('قربت تخلص', style: TextStyle(color: Color(0xFFB45309), fontWeight: FontWeight.w700)),
                  IconButton(
                    onPressed: () => _editRaw(context, r),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                ],
              ),
            ),
          );
        }),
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
    final name = TextEditingController(text: supplier?.name ?? '');
    final phone = TextEditingController(text: supplier?.phone ?? '');
    final notes = TextEditingController(text: supplier?.notes ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(supplier == null ? '+ مورد جديد' : 'تعديل المورد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المورد')),
            TextField(controller: phone, decoration: const InputDecoration(labelText: 'الهاتف')),
            TextField(controller: notes, decoration: const InputDecoration(labelText: 'ملاحظات')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _ckBurgundy),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    onState(await ApiService.instance.saveCentralKitchenSupplier(
      restaurantId: restaurantId,
      id: supplier?.id,
      name: name.text.trim(),
      phone: phone.text.trim(),
      notes: notes.text.trim(),
    ));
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

  Future<void> _purchaseInvoice(BuildContext context) async {
    if (state.suppliers.isEmpty || state.rawMaterials.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أضف مورداً ومادة خاماً أولاً')),
      );
      return;
    }
    var supplierId = state.suppliers.first.id;
    var paymentStatus = 'full';
    final paidCtrl = TextEditingController();
    final lines = <_PurchaseLineDraft>[
      _PurchaseLineDraft(
        state.rawMaterials.first.id,
        TextEditingController(text: '1'),
        TextEditingController(text: '0'),
      ),
    ];

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          double total = 0;
          for (final line in lines) {
            final q = double.tryParse(line.qty.text.replaceAll(',', '.')) ?? 0;
            final c = double.tryParse(line.cost.text.replaceAll(',', '.')) ?? 0;
            total += q * c;
          }
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom, left: 16, right: 16, top: 16),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('فاتورة شراء', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                  DropdownButtonFormField<String>(
                    value: supplierId,
                    items: state.suppliers
                        .map((s) => DropdownMenuItem(value: s.id, child: Text(s.name)))
                        .toList(),
                    onChanged: (v) => setLocal(() => supplierId = v ?? supplierId),
                    decoration: const InputDecoration(labelText: 'المورد', border: OutlineInputBorder()),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await _supplierForm(context);
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('+ مورد جديد'),
                  ),
                  ...lines.asMap().entries.map((e) {
                    final line = e.value;
                    return Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: line.rawId,
                            items: state.rawMaterials
                                .map((r) => DropdownMenuItem(value: r.id, child: Text(r.name)))
                                .toList(),
                            onChanged: (v) => line.rawId = v,
                            decoration: const InputDecoration(labelText: 'مادة'),
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: line.qty,
                            decoration: const InputDecoration(labelText: 'الكمية'),
                            onChanged: (_) => setLocal(() {}),
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: line.cost,
                            decoration: const InputDecoration(labelText: 'سعر'),
                            onChanged: (_) => setLocal(() {}),
                          ),
                        ),
                      ],
                    );
                  }),
                  Text('الإجمالي: ${total.toStringAsFixed(3)} د.ك', style: const TextStyle(fontWeight: FontWeight.w800)),
                  DropdownButtonFormField<String>(
                    value: paymentStatus,
                    items: const [
                      DropdownMenuItem(value: 'full', child: Text('مدفوعة بالكامل')),
                      DropdownMenuItem(value: 'deferred', child: Text('آجل / دفعة جزئية')),
                    ],
                    onChanged: (v) => setLocal(() => paymentStatus = v ?? 'full'),
                    decoration: const InputDecoration(labelText: 'حالة الفاتورة', border: OutlineInputBorder()),
                  ),
                  if (paymentStatus == 'deferred')
                    TextField(
                      controller: paidCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'المبلغ المدفوع الآن',
                        hintText: '0 — ${total.toStringAsFixed(3)}',
                      ),
                      onChanged: (_) => setLocal(() {}),
                    ),
                  if (paymentStatus == 'deferred')
                    Text(
                      'المتبقي: ${(total - (double.tryParse(paidCtrl.text.replaceAll(',', '.')) ?? 0).clamp(0, total)).toStringAsFixed(3)} د.ك',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: _ckBurgundy),
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('حفظ واعتماد'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (ok != true) return;
    double total = 0;
    final apiLines = <Map<String, dynamic>>[];
    for (final line in lines) {
      if (line.rawId == null) continue;
      final q = double.tryParse(line.qty.text.replaceAll(',', '.')) ?? 0;
      final c = double.tryParse(line.cost.text.replaceAll(',', '.')) ?? 0;
      if (q <= 0) continue;
      total += q * c;
      apiLines.add({'rawMaterialId': line.rawId, 'qty': q, 'unitCost': c});
    }
    if (apiLines.isEmpty) return;
    var mode = 'full';
    double? paid;
    if (paymentStatus == 'deferred') {
      paid = paidCtrl.text.trim().isEmpty ? 0 : double.tryParse(paidCtrl.text.replaceAll(',', '.')) ?? 0;
      mode = (paid) > 0.0005 ? 'partial' : 'credit';
    }
    onState(await ApiService.instance.createCentralKitchenPurchase(
      restaurantId: restaurantId,
      body: {
        'supplierId': supplierId,
        'lines': apiLines,
        'paymentMode': mode,
        if (paymentStatus == 'deferred') 'amountPaid': paid ?? 0,
      },
    ));
  }

  Future<void> _paySupplier(
    BuildContext context,
    CentralKitchenSupplier s, {
    bool full = false,
  }) async {
    if (full) {
      onState(await ApiService.instance.payCentralKitchenSupplier(
        restaurantId: restaurantId,
        supplierId: s.id,
        amount: s.remaining,
        note: 'تسوية كاملة',
      ));
      return;
    }
    final amount = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('دفعة — ${s.name}'),
        content: TextField(
          controller: amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: 'المبلغ (متبقي ${s.remaining.toStringAsFixed(3)})'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _ckBurgundy),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تسجيل'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final pay = double.tryParse(amount.text.replaceAll(',', '.'));
    if (pay == null || pay <= 0) return;
    onState(await ApiService.instance.payCentralKitchenSupplier(
      restaurantId: restaurantId,
      supplierId: s.id,
      amount: pay,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            FilledButton.icon(
              onPressed: () => _purchaseInvoice(context),
              icon: const Icon(Icons.receipt_long),
              label: const Text('فاتورة شراء'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => _supplierForm(context),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('+ مورد جديد'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Text('الموردون', style: TextStyle(fontWeight: FontWeight.w800, color: _ckBurgundy)),
        ...state.suppliers.map(
          (s) => Card(
            child: ListTile(
              title: Text(s.name),
              subtitle: Text(
                'مشتريات ${s.purchases.toStringAsFixed(3)} · مدفوع ${s.paid.toStringAsFixed(3)} · متبقي ${s.remaining.toStringAsFixed(3)} د.ك',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (s.remaining > 0.0005) ...[
                    TextButton(
                      onPressed: () => _paySupplier(context, s, full: true),
                      child: const Text('تسوية'),
                    ),
                    TextButton(
                      onPressed: () => _paySupplier(context, s),
                      child: const Text('دفعة'),
                    ),
                  ],
                  IconButton(
                    tooltip: 'تعديل',
                    onPressed: () => _supplierForm(context, supplier: s),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    onPressed: () => _deleteSupplier(context, s),
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                  ),
                ],
              ),
            ),
          ),
        ),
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