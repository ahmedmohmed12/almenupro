import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/menu_item.dart';
import '../../models/spin_wheel.dart';
import '../../services/api_service.dart';
import '../../services/super_admin_scope_service.dart';
import 'admin_responsive_layout.dart';

class AdminSpinWheelPanel extends StatefulWidget {
  const AdminSpinWheelPanel({super.key});

  @override
  State<AdminSpinWheelPanel> createState() => _AdminSpinWheelPanelState();
}

class _AdminSpinWheelPanelState extends State<AdminSpinWheelPanel> {
  var _loading = true;
  var _saving = false;
  SpinWheelAdminConfig _config = const SpinWheelAdminConfig();
  List<MenuItem> _menuItems = const [];
  String? _error;

  static const _maroon = Color(0xFF6B1124);

  @override
  void initState() {
    super.initState();
    SuperAdminScopeService.instance.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    SuperAdminScopeService.instance.removeListener(_reload);
    super.dispose();
  }

  String get _restaurantId =>
      SuperAdminScopeService.instance.effectiveRestaurantId;

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final config = await ApiService.instance.fetchSpinWheelAdminConfig(
        restaurantId: _restaurantId,
      );
      List<MenuItem> items = const [];
      try {
        final page = await ApiService.instance.fetchItemsPage(
          restaurantId: _restaurantId,
          lite: true,
          limit: 120,
        );
        items = page.items;
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _config = config;
        _menuItems = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final saved = await ApiService.instance.saveSpinWheelAdminConfig(
        _config.copyWith(restaurantId: _restaurantId),
        restaurantId: _restaurantId,
      );
      if (!mounted) return;
      setState(() {
        _config = saved;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ إعدادات عجلة الحظ')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  void _addSegment() {
    final next = List<SpinWheelSegment>.from(_config.segments);
    next.add(
      SpinWheelSegment(
        id: 'seg_${DateTime.now().millisecondsSinceEpoch}',
        title: 'شريحة جديدة',
        color: const Color(0xFF6B1124),
        textColor: Colors.white,
        sortOrder: next.length,
        segmentIndex: next.length,
        probabilityWeight: 1,
      ),
    );
    setState(() => _config = _config.copyWithSegments(next));
  }

  void _removeSegment(int index) {
    final next = List<SpinWheelSegment>.from(_config.segments)..removeAt(index);
    for (var i = 0; i < next.length; i++) {
      next[i] = next[i].copyWith(sortOrder: i, segmentIndex: i);
    }
    setState(() => _config = _config.copyWithSegments(next));
  }

  void _moveSegment(int index, int delta) {
    final next = List<SpinWheelSegment>.from(_config.segments);
    final target = index + delta;
    if (target < 0 || target >= next.length) return;
    final row = next.removeAt(index);
    next.insert(target, row);
    for (var i = 0; i < next.length; i++) {
      next[i] = next[i].copyWith(sortOrder: i, segmentIndex: i);
    }
    setState(() => _config = _config.copyWithSegments(next));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _maroon));
    }
    if (_error != null) {
      return Center(child: Text(_error!));
    }
    return AdminResponsivePage(
      scrollable: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AdminSectionHeader(
            icon: Icons.casino_outlined,
            title: 'عجلة الحظ',
            subtitle: 'إدارة الشرائح والجوائز وتفعيل العجلة في واجهة العملاء',
          ),
          const SizedBox(height: 12),
                  SwitchListTile(
                    title: const Text('تفعيل عجلة الحظ'),
                    value: _config.isEnabled,
                    activeThumbColor: _maroon,
                    onChanged: (v) =>
                        setState(() => _config = _config.copyWith(isEnabled: v)),
                  ),
                  SwitchListTile(
                    title: const Text('السماح بالتخطي'),
                    value: _config.allowSkip,
                    onChanged: (v) =>
                        setState(() => _config = _config.copyWith(allowSkip: v)),
                  ),
                  TextFormField(
                    initialValue: _config.minOrderAmount.toString(),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'الحد الأدنى للطلب (د.ك)',
                    ),
                    onChanged: (v) {
                      final n = double.tryParse(v) ?? _config.minOrderAmount;
                      setState(
                        () => _config = _config.copyWith(minOrderAmount: n),
                      );
                    },
                  ),
                  TextFormField(
                    initialValue: _config.rewardValidityHours.toString(),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'صلاحية الجائزة (ساعات)',
                    ),
                    onChanged: (v) {
                      final n = int.tryParse(v) ?? _config.rewardValidityHours;
                      setState(
                        () => _config = _config.copyWith(rewardValidityHours: n),
                      );
                    },
                  ),
                  TextFormField(
                    initialValue: _config.repeatPolicyHours.toString(),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'منع التكرار لنفس الهاتف (ساعات، 0 = بدون)',
                    ),
                    onChanged: (v) {
                      final n = int.tryParse(v) ?? _config.repeatPolicyHours;
                      setState(
                        () => _config = _config.copyWith(repeatPolicyHours: n),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Text(
                        'شرائح العجلة',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: _addSegment,
                        icon: const Icon(Icons.add),
                        label: const Text('إضافة شريحة'),
                      ),
                    ],
                  ),
                  ..._config.segments.asMap().entries.map((entry) {
                    final i = entry.key;
                    final seg = entry.value;
                    return _segmentCard(i, seg);
                  }),
                  const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(
              backgroundColor: _maroon,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: Text(_saving ? 'جاري الحفظ...' : 'حفظ الإعدادات'),
          ),
        ],
      ),
    );
  }

  Widget _segmentCard(int index, SpinWheelSegment seg) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: index > 0 ? () => _moveSegment(index, -1) : null,
                  icon: const Icon(Icons.arrow_upward),
                ),
                IconButton(
                  onPressed: index < _config.segments.length - 1
                      ? () => _moveSegment(index, 1)
                      : null,
                  icon: const Icon(Icons.arrow_downward),
                ),
                Expanded(
                  child: TextFormField(
                    initialValue: seg.title,
                    decoration: const InputDecoration(labelText: 'عنوان الشريحة'),
                    onChanged: (v) {
                      final next = List<SpinWheelSegment>.from(_config.segments);
                      next[index] = seg.copyWith(title: v);
                      setState(() => _config = _config.copyWithSegments(next));
                    },
                  ),
                ),
                IconButton(
                  onPressed: () => _removeSegment(index),
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: seg.rewardType,
              decoration: const InputDecoration(labelText: 'نوع الجائزة'),
              items: const [
                DropdownMenuItem(
                  value: 'discount_percentage',
                  child: Text('خصم نسبة %'),
                ),
                DropdownMenuItem(
                  value: 'discount_fixed',
                  child: Text('خصم مبلغ ثابت'),
                ),
                DropdownMenuItem(value: 'free_item', child: Text('صنف هدية')),
                DropdownMenuItem(value: 'no_reward', child: Text('بدون جائزة')),
              ],
              onChanged: (v) {
                if (v == null) return;
                final next = List<SpinWheelSegment>.from(_config.segments);
                next[index] = seg.copyWith(rewardType: v);
                setState(() => _config = _config.copyWithSegments(next));
              },
            ),
            if (seg.rewardType == 'discount_percentage' ||
                seg.rewardType == 'discount_fixed')
              TextFormField(
                initialValue: seg.rewardValue.toString(),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'قيمة الخصم'),
                onChanged: (v) {
                  final n = double.tryParse(v) ?? 0;
                  final next = List<SpinWheelSegment>.from(_config.segments);
                  next[index] = seg.copyWith(rewardValue: n);
                  setState(() => _config = _config.copyWithSegments(next));
                },
              ),
            if (seg.rewardType == 'free_item')
              DropdownButtonFormField<int>(
                initialValue: int.tryParse(seg.freeMenuItemId ?? ''),
                decoration: const InputDecoration(labelText: 'صنف الهدية'),
                items: _menuItems
                    .map(
                      (m) => DropdownMenuItem(
                        value: m.id,
                        child: Text(m.name, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  final next = List<SpinWheelSegment>.from(_config.segments);
                  next[index] = seg.copyWith(
                    freeMenuItemId: v?.toString(),
                  );
                  setState(() => _config = _config.copyWithSegments(next));
                },
              ),
            TextFormField(
              initialValue: seg.probabilityWeight.toString(),
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'وزن الاحتمالية',
              ),
              onChanged: (v) {
                final n = double.tryParse(v) ?? 1;
                final next = List<SpinWheelSegment>.from(_config.segments);
                next[index] = seg.copyWith(probabilityWeight: n);
                setState(() => _config = _config.copyWithSegments(next));
              },
            ),
          ],
        ),
      ),
    );
  }

}

extension on SpinWheelAdminConfig {
  SpinWheelAdminConfig copyWith({
    bool? isEnabled,
    double? minOrderAmount,
    int? rewardValidityHours,
    int? repeatPolicyHours,
    bool? allowSkip,
    List<SpinWheelSegment>? segments,
    String? restaurantId,
  }) {
    return SpinWheelAdminConfig(
      isEnabled: isEnabled ?? this.isEnabled,
      minOrderAmount: minOrderAmount ?? this.minOrderAmount,
      rewardValidityHours: rewardValidityHours ?? this.rewardValidityHours,
      repeatPolicyHours: repeatPolicyHours ?? this.repeatPolicyHours,
      allowSkip: allowSkip ?? this.allowSkip,
      segments: segments ?? this.segments,
      restaurantId: restaurantId ?? this.restaurantId,
    );
  }

  SpinWheelAdminConfig copyWithSegments(List<SpinWheelSegment> segments) =>
      copyWith(segments: segments);
}