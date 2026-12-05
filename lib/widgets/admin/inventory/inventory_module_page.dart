import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../services/admin_auth_service.dart';
import '../../../services/inventory_api_service.dart';
import '../../../services/super_admin_scope_service.dart';
import '../../../utils/inventory_uom.dart';
import 'inventory_theme.dart';
import 'inventory_transactions_pane.dart';
import 'inventory_reports_pane.dart';
import 'inventory_purchases_suppliers_pane.dart';

/// Main inventory & costing hub — items, daily moves, reports (Foodics-style).
class InventoryModulePage extends StatefulWidget {
  const InventoryModulePage({super.key, this.initialTabIndex = 0});

  final int initialTabIndex;

  @override
  State<InventoryModulePage> createState() => _InventoryModulePageState();
}

class _InventoryModulePageState extends State<InventoryModulePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  var _bootstrapping = true;
  var _refreshing = false;
  String? _error;
  var _enabled = false;
  List<Map<String, dynamic>> _items = const [];
  List<Map<String, dynamic>> _levels = const [];
  var _includeArchived = false;

  String get _restaurantId {
    final scoped = SuperAdminScopeService.instance.effectiveRestaurantId.trim();
    if (scoped.isNotEmpty) return scoped;
    return (AdminAuthService.instance.restaurantId ?? '').trim();
  }

  @override
  void initState() {
    super.initState();
    final startTab = widget.initialTabIndex.clamp(0, 4);
    _tabs = TabController(length: 5, vsync: this, initialIndex: startTab);
    SuperAdminScopeService.instance.addListener(_onScopeChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_bootstrap()));
  }

  @override
  void dispose() {
    SuperAdminScopeService.instance.removeListener(_onScopeChanged);
    _tabs.dispose();
    super.dispose();
  }

  void _onScopeChanged() {
    if (!mounted) return;
    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    if (_restaurantId.isEmpty) {
      if (!mounted) return;
      setState(() {
        _bootstrapping = false;
        _enabled = false;
        _error =
            'لم يُحدَّد المطعم. اختر مطعماً من الشريط العلوي (سوبر أدمن) ثم أعد فتح المخزون.';
      });
      return;
    }

    setState(() {
      if (_bootstrapping) {
        _bootstrapping = true;
      } else {
        _refreshing = true;
      }
      _error = null;
    });

    try {
      final enabled = await InventoryApiService.instance.fetchEnabled(
        restaurantId: _restaurantId,
      );
      if (!enabled) {
        if (!mounted) return;
        setState(() {
          _enabled = false;
          _bootstrapping = false;
          _refreshing = false;
          _error =
              'فعّل المخزون من إعدادات المطعم (المخزون والتكلفة) ثم أعد المحاولة.';
        });
        return;
      }

      List<Map<String, dynamic>> items = const [];
      List<Map<String, dynamic>> levels = const [];

      try {
        items = await InventoryApiService.instance.fetchItems(
          restaurantId: _restaurantId,
          includeArchived: _includeArchived,
        );
      } catch (itemsError) {
        if (!mounted) return;
        setState(() {
          _enabled = true;
          _bootstrapping = false;
          _refreshing = false;
          _error = itemsError.toString().replaceFirst('Exception: ', '');
        });
        return;
      }

      try {
        levels = await InventoryApiService.instance.reportLevels(
          restaurantId: _restaurantId,
        );
      } catch (_) {
        levels = const [];
      }

      if (!mounted) return;
      setState(() {
        _enabled = true;
        _items = items;
        _levels = levels;
        _bootstrapping = false;
        _refreshing = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _bootstrapping = false;
        _refreshing = false;
        _error = error.toString().replaceFirst('Exception: ', '');
        if (_error != null && _error!.isEmpty) {
          _error = 'تعذر تحميل المخزون. تحقق من الاتصال بالسيرفر.';
        }
      });
    }
  }

  static const _uomChoices = [
    ('g', 'غرام (g)'),
    ('kg', 'كيلو (kg)'),
    ('ml', 'مل (ml)'),
    ('l', 'لتر (l)'),
    ('piece', 'حبة'),
    ('bunch', 'ربطة'),
    ('portion', 'حصة'),
    ('unit', 'وحدة'),
  ];

  String _formatMinReorder(Object? value) {
    final n = (value as num?)?.toDouble();
    if (n == null || n <= 0) return '';
    if (n == n.roundToDouble()) return n.toStringAsFixed(0);
    return n.toStringAsFixed(3);
  }

  double? _parseMinReorder(String raw) {
    final trimmed = raw.trim().replaceAll(',', '.');
    if (trimmed.isEmpty) return null;
    final parsed = double.tryParse(trimmed);
    if (parsed == null || parsed < 0) return null;
    return parsed;
  }

  Future<void> _showAddItemDialog({bool prep = false}) async {
    await _showItemEditorDialog(prep: prep);
  }

  Future<void> _showItemEditorDialog({
    bool prep = false,
    Map<String, dynamic>? existing,
  }) async {
    final editing = existing != null;
    final itemId = existing?['id']?.toString() ?? '';
    var itemType =
        editing ? (existing!['itemType']?.toString() ?? 'RAW') : (prep ? 'PREP' : 'RAW');
    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final categoryCtrl = TextEditingController(
      text: existing?['category']?.toString() ?? (prep ? 'تحضير' : 'خام'),
    );
    final minReorderCtrl = TextEditingController(
      text: _formatMinReorder(
        existing?['minStockAlert'] ??
            existing?['minLevel'] ??
            existing?['minStock'] ??
            existing?['reorderLevel'],
      ),
    );
    var recipeUom = existing?['recipeUom']?.toString() ??
        existing?['ingredientUom']?.toString() ??
        (prep ? 'portion' : 'g');
    var storageUom = existing?['storageUom']?.toString() ?? (prep ? 'portion' : 'kg');
    var factor = (existing?['storageToRecipeFactor'] as num?)?.toDouble() ??
        (existing?['conversionFactor'] as num?)?.toDouble() ??
        (prep ? 1.0 : 1000.0);
    var isActive = existing?['isActive'] != false;
    String? unitPresetId = existing?['unitPresetId']?.toString();
    var purchasingUnits = <Map<String, dynamic>>[];
    final rawPu = existing?['purchasingUnits'];
    if (rawPu is List) {
      purchasingUnits = rawPu.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    String? usageHint;

    if (editing && itemId.isNotEmpty) {
      try {
        final usagePayload =
            await InventoryApiService.instance.fetchItemUsage(itemId, restaurantId: _restaurantId);
        final usage = usagePayload['usage'] as Map<String, dynamic>? ?? {};
        if (usage['hasHistory'] == true) {
          usageHint =
              'هذه المادة مرتبطة بـ ${usage['moveCount'] ?? 0} حركة و ${usage['recipeLinkCount'] ?? 0} وصفة. '
              'تعديل الوحدات أو المعامل لا يغيّر البيانات التاريخية.';
        }
      } catch (_) {}
    }

    if (!mounted) return;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                editing
                    ? 'تعديل مادة'
                    : (itemType == 'PREP' ? 'إضافة تحضير (PREP)' : 'إضافة مادة خام (RAW)'),
              ),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (usageHint != null) ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF3E0),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(usageHint!, style: const TextStyle(fontSize: 12)),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'الاسم *',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: categoryCtrl,
                        decoration: const InputDecoration(
                          labelText: 'التصنيف',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: itemType,
                        decoration: const InputDecoration(
                          labelText: 'النوع',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'RAW', child: Text('خام (RAW)')),
                          DropdownMenuItem(value: 'PREP', child: Text('تحضير (PREP)')),
                        ],
                        onChanged: (v) => setDialogState(() => itemType = v ?? itemType),
                      ),
                      if (editing) ...[
                        const SizedBox(height: 12),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('نشط في القوائم والحركات الجديدة'),
                          value: isActive,
                          onChanged: (v) => setDialogState(() => isActive = v),
                        ),
                      ],
                      if (itemType == 'RAW') ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          value: unitPresetId,
                          decoration: const InputDecoration(
                            labelText: 'قالب وحدات سريع (Foodics)',
                            border: OutlineInputBorder(),
                            helperText: 'وحدة التخزين = وحدة الوصفة الأساسية',
                          ),
                          items: [
                            const DropdownMenuItem(value: null, child: Text('بدون قالب — يدوي')),
                            ...kInventoryUnitPresets.entries.map(
                              (e) => DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value['labelAr'] as String),
                              ),
                            ),
                          ],
                          onChanged: (v) => setDialogState(() {
                            unitPresetId = v;
                            if (v != null && kInventoryUnitPresets.containsKey(v)) {
                              final preset = kInventoryUnitPresets[v]!;
                              recipeUom = preset['recipeUom'] as String;
                              storageUom = preset['storageUom'] as String;
                              factor = (preset['storageToRecipeFactor'] as num).toDouble();
                              purchasingUnits = (preset['purchasingUnits'] as List)
                                  .map((u) => Map<String, dynamic>.from(u as Map))
                                  .toList();
                            }
                          }),
                        ),
                        if (purchasingUnits.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            'وحدات الشراء → أساس ${InventoryUom.labelAr(storageUom)}',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          ...purchasingUnits.map(
                            (u) => Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                '• ${u['name']} = ${u['factorToStorage']} ${InventoryUom.labelAr(storageUom)}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                        ],
                      ],
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: _uomChoices.any((e) => e.$1 == recipeUom)
                            ? recipeUom
                            : 'unit',
                        decoration: const InputDecoration(
                          labelText: 'وحدة الوصفة الأساس',
                          border: OutlineInputBorder(),
                        ),
                        items: _uomChoices
                            .map((e) => DropdownMenuItem(value: e.$1, child: Text(e.$2)))
                            .toList(),
                        onChanged: (v) => setDialogState(() => recipeUom = v ?? recipeUom),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: _uomChoices.any((e) => e.$1 == storageUom)
                            ? storageUom
                            : 'unit',
                        decoration: const InputDecoration(
                          labelText: 'وحدة التخزين (= الوصفة عند القالب)',
                          border: OutlineInputBorder(),
                        ),
                        items: _uomChoices
                            .map((e) => DropdownMenuItem(value: e.$1, child: Text(e.$2)))
                            .toList(),
                        onChanged: (v) => setDialogState(() => storageUom = v ?? storageUom),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: factor.toString(),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'معامل التخزين → الوصفة',
                          border: OutlineInputBorder(),
                          helperText: 'مثال: 1 كغ = 1000 غ → المعامل 1000',
                        ),
                        onChanged: (v) => factor = double.tryParse(v) ?? factor,
                      ),
                      if (itemType == 'RAW') ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: minReorderCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                          ],
                          decoration: InputDecoration(
                            labelText: 'الحد الأدنى للشراء',
                            border: const OutlineInputBorder(),
                            helperText:
                                'يُستخدم لتنبيه «قربت تخلص» و«خلصت» في لوحة المتابعة والمشتريات (${recipeUom})',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: FilledButton.styleFrom(backgroundColor: InventoryTheme.burgundy),
                  child: Text(editing ? 'حفظ التعديل' : 'حفظ'),
                ),
              ],
            );
          },
        );
      },
    );

    if (saved != true || !mounted) return;
    final name = nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل اسم المادة')),
      );
      return;
    }

    final primaryPu = purchasingUnits.isNotEmpty ? purchasingUnits.first : null;
    final payload = {
      'name': name,
      'category': categoryCtrl.text.trim(),
      'itemType': itemType,
      'recipeUom': recipeUom,
      'ingredientUom': recipeUom,
      'storageUom': storageUom,
      'purchaseUom': primaryPu?['name']?.toString() ?? storageUom,
      'purchaseToStorageFactor': (primaryPu?['factorToStorage'] as num?)?.toDouble() ?? 1,
      'storageToRecipeFactor': factor,
      if (unitPresetId != null && unitPresetId!.isNotEmpty) 'unitPresetId': unitPresetId,
      if (purchasingUnits.isNotEmpty) 'purchasingUnits': purchasingUnits,
      if (editing) 'isActive': isActive,
      if (itemType == 'RAW') ...{
        'minStockAlert': _parseMinReorder(minReorderCtrl.text) ?? 0,
        'minLevel': _parseMinReorder(minReorderCtrl.text) ?? 0,
        'minStock': _parseMinReorder(minReorderCtrl.text) ?? 0,
        'reorderLevel': _parseMinReorder(minReorderCtrl.text) ?? 0,
      },
    };

    try {
      if (editing) {
        await _patchItemWithSensitiveGuard(itemId, payload);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم تحديث «$name»')),
        );
      } else {
        await InventoryApiService.instance.createItem(payload, restaurantId: _restaurantId);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تمت إضافة «$name»')),
        );
      }
      await _bootstrap();
    } on InventoryItemMutationException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _patchItemWithSensitiveGuard(
    String itemId,
    Map<String, dynamic> payload, {
    bool acknowledged = false,
  }) async {
    final body = {
      ...payload,
      if (acknowledged) 'acknowledgeSensitiveChange': true,
    };
    try {
      await InventoryApiService.instance.patchItem(itemId, body, restaurantId: _restaurantId);
    } on InventoryItemMutationException catch (e) {
      if (e.errorCode != 'SENSITIVE_CHANGE_WARNING' || !mounted) rethrow;
      final warnings = e.warnings ?? const [];
      final lines = warnings
          .map((w) => w is Map ? w['messageAr']?.toString() : w.toString())
          .whereType<String>()
          .where((s) => s.isNotEmpty)
          .join('\n• ');
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('تأكيد تعديل الوحدات / المعامل'),
          content: SingleChildScrollView(
            child: Text(
              '• $lines\n\nلن تُعدَّل تكاليف الحركات المغلقة أو تقارير COGS التاريخية. هل تريد المتابعة؟',
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('متابعة بحذر'),
            ),
          ],
        ),
      );
      if (confirm == true) {
        await _patchItemWithSensitiveGuard(itemId, payload, acknowledged: true);
      } else {
        rethrow;
      }
    }
  }

  Future<void> _confirmRemoveItem(Map<String, dynamic> row) async {
    final itemId = row['id']?.toString() ?? '';
    if (itemId.isEmpty) return;

    Map<String, dynamic> usagePayload;
    try {
      usagePayload =
          await InventoryApiService.instance.fetchItemUsage(itemId, restaurantId: _restaurantId);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
      return;
    }

    final usage = usagePayload['usage'] as Map<String, dynamic>? ?? {};
    final canDelete = usagePayload['canHardDelete'] == true || usage['canHardDelete'] == true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(canDelete ? 'حذف المادة نهائياً؟' : 'تعطيل وأرشفة المادة؟'),
        content: Text(
          canDelete
              ? 'لا توجد حركات أو وصفات مرتبطة. سيتم حذف «${row['name']}» بشكل دائم.'
              : 'توجد ${usage['moveCount'] ?? 0} حركة و ${usage['recipeLinkCount'] ?? 0} ارتباط وصفة. '
                  'سيُحفَظ السجل التاريخي وتُخفى المادة من الاختيارات الجديدة.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: canDelete ? Colors.red : InventoryTheme.burgundy,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(canDelete ? 'حذف' : 'تعطيل / أرشفة'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      if (canDelete) {
        await InventoryApiService.instance.deleteItem(itemId, restaurantId: _restaurantId);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم الحذف')),
        );
      } else {
        await InventoryApiService.instance.patchItem(
          itemId,
          {'isActive': false},
          restaurantId: _restaurantId,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم التعطيل والأرشفة — السجل التاريخي محفوظ')),
        );
      }
      await _bootstrap();
    } on InventoryItemMutationException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: InventoryTheme.surface,
        appBar: AppBar(
          backgroundColor: InventoryTheme.burgundy,
          foregroundColor: Colors.white,
          title: const Row(
            children: [
              Icon(Icons.inventory_2_outlined),
              SizedBox(width: 8),
              Text('المخزون والتكلفة'),
            ],
          ),
          actions: [
            if (_refreshing)
              const Padding(
                padding: EdgeInsetsDirectional.only(end: 8),
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white70,
                  ),
                ),
              ),
            IconButton(
              onPressed: _bootstrap,
              icon: const Icon(Icons.refresh),
              tooltip: 'تحديث',
            ),
          ],
          bottom: TabBar(
            controller: _tabs,
            indicatorColor: InventoryTheme.accent,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            isScrollable: true,
            tabs: const [
              Tab(text: 'المواد والتحضيرات'),
              Tab(text: 'الحركات اليومية'),
              Tab(text: 'المشتريات والموردين'),
              Tab(text: 'التقارير'),
              Tab(text: 'مستويات المخزون'),
            ],
          ),
        ),
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_bootstrapping) {
      return const Center(
        child: CircularProgressIndicator(color: InventoryTheme.burgundy),
      );
    }
    if (_error != null && !_enabled) {
      return _errorPanel(_error!);
    }
    if (!_enabled) {
      return _errorPanel('المخزون غير مفعّل لهذا المطعم.');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Material(
            color: const Color(0xFFFFEBEE),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(_error!, style: const TextStyle(color: Color(0xFFC62828))),
            ),
          ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            physics: const ClampingScrollPhysics(),
            children: [
              SizedBox.expand(child: _itemsTab()),
              SizedBox.expand(child: _transactionsTab()),
              SizedBox.expand(child: _purchasesSuppliersTab()),
              SizedBox.expand(child: _reportsTab()),
              SizedBox.expand(child: _levelsTab()),
            ],
          ),
        ),
      ],
    );
  }

  Widget _errorPanel(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.inventory_2_outlined, size: 48, color: Color(0xFF9E9E9E)),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _bootstrap,
              style: FilledButton.styleFrom(backgroundColor: InventoryTheme.burgundy),
              child: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _itemsTab() {
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilterChip(
                  label: const Text('عرض المؤرشف'),
                  selected: _includeArchived,
                  onSelected: (value) {
                    setState(() => _includeArchived = value);
                    unawaited(_bootstrap());
                  },
                ),
                FilledButton.icon(
                  onPressed: () => _showAddItemDialog(prep: false),
                  style: FilledButton.styleFrom(
                    backgroundColor: InventoryTheme.accent,
                    foregroundColor: Colors.black87,
                  ),
                  icon: const Icon(Icons.egg_alt_outlined),
                  label: const Text('إضافة مادة خام'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _showAddItemDialog(prep: true),
                  icon: const Icon(Icons.soup_kitchen_outlined),
                  label: const Text('إضافة تحضير'),
                ),
              ],
            ),
          ),
        ),
        if (_items.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'لا توجد مواد في المخزون بعد.\nابدأ بإضافة مادة خام (مثل: دجاج، لحم، أرز) ثم سجّل مشتريات من تبويب الحركات.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF616161), height: 1.5),
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList.separated(
              itemCount: _items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final row = _items[index];
                final type = row['itemType']?.toString() ?? 'RAW';
                final qty = row['currentQty'] ?? 0;
                final avg = row['avgCost'] ?? 0;
                final active = row['isActive'] != false;
                final minReorder = (row['minStockAlert'] as num?)?.toDouble() ??
                    (row['minLevel'] as num?)?.toDouble() ??
                    (row['minStock'] as num?)?.toDouble() ??
                    (row['reorderLevel'] as num?)?.toDouble();
                return Card(
                  color: active ? null : const Color(0xFFF5F5F5),
                  child: ListTile(
                    title: Text(row['name']?.toString() ?? '—'),
                    subtitle: Text(
                      '$type • ${row['recipeUom'] ?? row['ingredientUom'] ?? 'وحدة'} • '
                      'معامل ${row['storageToRecipeFactor'] ?? row['conversionFactor'] ?? 1} • AVCO $avg'
                      '${minReorder != null && minReorder > 0 ? ' • حد شراء $minReorder' : ''}'
                      '${active ? '' : ' • مؤرشف'}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('$qty', style: const TextStyle(fontWeight: FontWeight.w800)),
                        PopupMenuButton<String>(
                          onSelected: (action) async {
                            switch (action) {
                              case 'edit':
                                await _showItemEditorDialog(existing: row);
                              case 'remove':
                                await _confirmRemoveItem(row);
                            }
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(value: 'edit', child: Text('تعديل')),
                            PopupMenuItem(value: 'remove', child: Text('حذف / أرشفة')),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }

  Widget _purchasesSuppliersTab() {
    return InventoryPurchasesSuppliersPane(
      restaurantId: _restaurantId,
      stockItems: _items,
      onRefresh: _bootstrap,
    );
  }

  Widget _transactionsTab() {
    final activeStock = _items.where((row) => row['isActive'] != false).toList();
    return InventoryTransactionsPane(
      restaurantId: _restaurantId,
      stockItems: activeStock,
      onRefresh: _bootstrap,
    );
  }

  Widget _reportsTab() {
    return InventoryReportsPane(restaurantId: _restaurantId);
  }

  Widget _levelsTab() {
    if (_levels.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'لا توجد مستويات مخزون لعرضها بعد.\nأضف مواد ثم سجّل حركات أو مشتريات.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF616161), height: 1.5),
          ),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      scrollDirection: Axis.vertical,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowColor: WidgetStateProperty.all(InventoryTheme.burgundy),
          headingTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          columns: const [
            DataColumn(label: Text('الصنف')),
            DataColumn(label: Text('الكمية')),
            DataColumn(label: Text('AVCO')),
            DataColumn(label: Text('القيمة')),
            DataColumn(label: Text('الحالة')),
          ],
          rows: _levels.map((row) {
            return DataRow(
              cells: [
                DataCell(Text(row['name']?.toString() ?? '')),
                DataCell(Text('${row['currentQty'] ?? ''}')),
                DataCell(Text('${row['avgCost'] ?? ''}')),
                DataCell(Text('${row['totalValuation'] ?? ''}')),
                DataCell(InventoryStockBadge(code: row['stockStatus']?.toString() ?? 'OK')),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }
}