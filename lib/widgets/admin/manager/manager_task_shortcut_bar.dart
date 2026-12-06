import 'dart:async';

import 'package:flutter/material.dart';

import '../../../models/hr_models.dart';
import '../../../services/admin_auth_service.dart';
import '../../../services/cashier_drawer_expense_monitor_service.dart';
import '../../../services/hr_controller.dart';
import '../../../services/inventory_api_service.dart';
import '../../../services/pos_operations_service.dart';
import '../../../services/super_admin_scope_service.dart';

/// Four manager task shortcuts above the live dashboard title.
class ManagerTaskShortcutBar extends StatefulWidget {
  const ManagerTaskShortcutBar({
    super.key,
    required this.onOpenRawShortages,
    required this.onOpenHr,
    required this.onOpenCashierDrawer,
    required this.onOpenKitchenVoid,
    this.inventoryEnabled = true,
    this.showKitchenVoid = true,
  });

  final VoidCallback? onOpenRawShortages;
  final VoidCallback? onOpenHr;
  final VoidCallback? onOpenCashierDrawer;
  final VoidCallback? onOpenKitchenVoid;
  final bool inventoryEnabled;
  final bool showKitchenVoid;

  @override
  State<ManagerTaskShortcutBar> createState() => _ManagerTaskShortcutBarState();
}

class _ManagerTaskShortcutBarState extends State<ManagerTaskShortcutBar> {
  final _drawer = CashierDrawerExpenseMonitorService.instance;
  final _hr = HrController.instance;
  Timer? _poll;
  var _shortageCount = 0;
  var _kitchenVoidCount = 0;

  String get _restaurantId {
    if (AdminAuthService.instance.isRestaurantAdmin) {
      return AdminAuthService.instance.restaurantId ?? '';
    }
    return SuperAdminScopeService.instance.effectiveRestaurantId;
  }

  int get _hrTaskCount {
    final now = DateTime.now();
    return _hr.alertCount(DocAlertLevel.critical, now) +
        _hr.alertCount(DocAlertLevel.urgent, now) +
        _hr.alertCount(DocAlertLevel.warning, now);
  }

  @override
  void initState() {
    super.initState();
    _drawer.addListener(_rebuild);
    _hr.addListener(_rebuild);
    SuperAdminScopeService.instance.addListener(_rebuild);
    if (!_hr.ready) unawaited(_hr.load());
    if (!_drawer.isRunning) unawaited(_drawer.start());
    unawaited(_refreshCounts());
    _poll = Timer.periodic(const Duration(seconds: 22), (_) => unawaited(_refreshCounts()));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _drawer.removeListener(_rebuild);
    _hr.removeListener(_rebuild);
    SuperAdminScopeService.instance.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  Future<void> _refreshCounts() async {
    var shortage = 0;
  if (widget.inventoryEnabled && _restaurantId.trim().isNotEmpty) {
      try {
        final enabled =
            await InventoryApiService.instance.fetchEnabled(restaurantId: _restaurantId);
        if (enabled) {
          final data = await InventoryApiService.instance.fetchStockAlerts(
            restaurantId: _restaurantId,
          );
          final low = (data['lowStock'] as List?)?.length ?? 0;
          final out = (data['depleted'] as List?)?.length ?? 0;
          shortage = low + out;
        }
      } catch (_) {}
    }
    var kitchen = 0;
    if (widget.showKitchenVoid) {
      try {
        final result = await PosOperationsService.instance.fetchKitchenVoidLiabilities(
          status: 'PENDING',
        );
        kitchen = result.summary.pendingCount;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _shortageCount = shortage;
      _kitchenVoidCount = kitchen;
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = <_ShortcutSpec>[
      _ShortcutSpec(
        title: 'نواقص المواد الخام',
        icon: Icons.inventory_2_outlined,
        count: widget.inventoryEnabled ? _shortageCount : 0,
        onTap: widget.onOpenRawShortages,
      ),
      _ShortcutSpec(
        title: 'شؤون الموظفين',
        icon: Icons.badge_outlined,
        count: _hrTaskCount,
        onTap: widget.onOpenHr,
      ),
      _ShortcutSpec(
        title: 'اعتماد درج الكاشير',
        icon: Icons.point_of_sale_outlined,
        count: _drawer.pendingCount,
        onTap: widget.onOpenCashierDrawer,
      ),
      if (widget.showKitchenVoid)
        _ShortcutSpec(
          title: 'مسؤوليات إلغاء المطبخ',
          icon: Icons.no_food_outlined,
          count: _kitchenVoidCount,
          onTap: widget.onOpenKitchenVoid,
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: items
              .map(
                (spec) => SizedBox(
                  width: wide ? (constraints.maxWidth - 30) / 4 : null,
                  child: _TaskTile(spec: spec, compact: !wide),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _ShortcutSpec {
  const _ShortcutSpec({
    required this.title,
    required this.icon,
    required this.count,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final int count;
  final VoidCallback? onTap;
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.spec, required this.compact});

  final _ShortcutSpec spec;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final hot = spec.count > 0;
    final bg = hot ? const Color(0xFFDC2626) : const Color(0xFFF1F5F9);
    final fg = hot ? Colors.white : const Color(0xFF475569);
    final border = hot ? const Color(0xFFB91C1C) : const Color(0xFFE2E8F0);
    final countBg = hot ? Colors.white : const Color(0xFFE2E8F0);
    final countFg = hot ? const Color(0xFFB91C1C) : const Color(0xFF64748B);

    return Material(
      color: bg,
      elevation: hot ? 2 : 0,
      shadowColor: hot ? const Color(0xFFB91C1C).withValues(alpha: 0.35) : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: spec.onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: compact ? 160 : null,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border, width: hot ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(spec.icon, size: 22, color: fg),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: countBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${spec.count}',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: countFg,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                spec.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  color: fg,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}