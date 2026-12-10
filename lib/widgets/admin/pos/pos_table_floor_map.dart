import 'package:flutter/material.dart';

import '../../../l10n/app_strings.dart';
import '../../../models/dining_table.dart';
import '../../../services/scheduled_orders_controller.dart';
import '../../../services/scheduled_release_engine.dart';
import 'pos_action_hub.dart';
import 'pos_theme.dart';

/// Fixed compact card height for the dining floor grid.
const double _kTableCardHeight = 122;

int _floorGridColumns(double floorWidth) {
  if (floorWidth < PosTheme.mobileBreakpoint) {
    return floorWidth < 400 ? 2 : 2;
  }
  if (floorWidth < 900) return 4;
  if (floorWidth < PosTheme.desktopMin) return 5;
  if (floorWidth < 1500) return 5;
  return 6;
}

class PosTableFloorMap extends StatelessWidget {
  const PosTableFloorMap({
    super.key,
    required this.tables,
    required this.onOpenTable,
    this.onRefresh,
  });

  final List<DiningTable> tables;
  final ValueChanged<DiningTable> onOpenTable;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ScheduledOrdersController.instance,
      builder: (context, _) => _buildFloor(context),
    );
  }

  Widget _buildFloor(BuildContext context) {
    final s = AppStrings.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final desktop = width >= PosTheme.desktopMin;
    final mobile = width < PosTheme.mobileBreakpoint;
    final floorWidth = desktop ? width - 280 : width;
    final gridColumns = _floorGridColumns(floorWidth);

    void openTable(DiningTable table) {
      if (scheduledTableIsLocked(
        ScheduledOrdersController.instance.orders,
        table.number,
        DateTime.now(),
      )) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('الطاولة ${table.number} محجوزة. لا يمكن إجلاس زبون آخر عليها الآن.')),
        );
        return;
      }
      onOpenTable(table);
    }

    final grouped = <String, List<DiningTable>>{};
    for (final table in tables) {
      grouped.putIfAbsent(table.zone, () => []).add(table);
    }

    final waiterCalls = tables.where((table) => table.isWaiterCall).toList();
    final checks = tables.where((table) => table.isAwaitingCheck).toList();

    final floor = RefreshIndicator(
      onRefresh: onRefresh ?? () async {},
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'طاولات الصالة',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'اختر طاولة لفتح الجلسة وتسجيل الطلب.',
                    style: TextStyle(color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: const [
                      _StatusLegend(color: PosOpsColors.ready, label: 'متاحة'),
                      _StatusLegend(color: PosOpsColors.busy, label: 'مشغولة'),
                      _StatusLegend(
                        color: Color(0xFF78716C),
                        label: 'محجوزة',
                      ),
                      _StatusLegend(
                        color: PosOpsColors.waiter,
                        label: 'طلب ويتر',
                      ),
                      _StatusLegend(
                        color: PosOpsColors.alert,
                        label: 'طلب حساب',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (tables.isEmpty)
            const SliverFillRemaining(
              child: Center(
                child: Text('لا توجد طاولات. أضفها من إدارة الطاولات.'),
              ),
            )
          else
            for (final entry in grouped.entries) ...[
              SliverPadding(
                padding: EdgeInsets.fromLTRB(16, mobile ? 8 : 12, 16, 8),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    entry.key,
                    style: TextStyle(
                      fontSize: mobile ? 15 : 16,
                      fontWeight: FontWeight.bold,
                      color: PosTheme.textPrimary,
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: mobile ? _floorGridColumns(width) : gridColumns,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    mainAxisExtent: _kTableCardHeight,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => _FloorTableTile(
                      table: entry.value[index],
                      onTap: () => openTable(entry.value[index]),
                    ),
                    childCount: entry.value.length,
                  ),
                ),
              ),
            ],
        ],
      ),
    );

    if (!desktop) return floor;

    return Row(
      children: [
        Expanded(child: floor),
        Material(
          color: Colors.white,
          elevation: 8,
          child: SizedBox(
            width: 280,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'تنبيهات الصالة',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 12),
                if (waiterCalls.isEmpty && checks.isEmpty)
                  Text(
                    'لا توجد إشارات من الزبائن حالياً.',
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                for (final table in waiterCalls)
                  _AlertTile(
                    table: table,
                    color: PosOpsColors.waiter,
                    label: table.waiterNote.isEmpty
                        ? 'طلب ويتر'
                        : table.waiterNote,
                    onTap: () => openTable(table),
                  ),
                for (final table in checks)
                  _AlertTile(
                    table: table,
                    color: PosOpsColors.alert,
                    label: _billRequestLabel(table, s),
                    onTap: () => openTable(table),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _AlertTile extends StatelessWidget {
  const _AlertTile({
    required this.table,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final DiningTable table;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: onTap,
        tileColor: Color.lerp(color, Colors.white, 0.86),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          table.displayName,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(label),
        leading: CircleAvatar(backgroundColor: color, radius: 8),
      ),
    );
  }
}

class _StatusLegend extends StatelessWidget {
  const _StatusLegend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final style = _tableCardStyle(color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: style.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 16,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 12,
              color: style.text,
            ),
          ),
        ],
      ),
    );
  }
}

class _TableCardStyle {
  const _TableCardStyle({
    required this.accent,
    required this.background,
    required this.border,
    required this.text,
    required this.muted,
  });

  final Color accent;
  final Color background;
  final Color border;
  final Color text;
  final Color muted;
}

_TableCardStyle _tableCardStyle(Color accent) {
  return _TableCardStyle(
    accent: accent,
    background: Color.lerp(accent, Colors.white, 0.91) ?? accent,
    border: Color.lerp(accent, Colors.white, 0.72) ?? accent,
    text: Color.lerp(accent, const Color(0xFF1F2937), 0.55) ?? accent,
    muted: Color.lerp(accent, const Color(0xFF6B7280), 0.45) ?? accent,
  );
}

Color _floorColor(DiningTable table) {
  if (table.isAwaitingCheck) return PosOpsColors.alert;
  if (table.isWaiterCall) return PosOpsColors.waiter;
  if (scheduledTableIsLocked(
    ScheduledOrdersController.instance.orders,
    table.number,
    DateTime.now(),
  )) {
    return const Color(0xFF78716C);
  }
  if (table.isOccupied) return PosOpsColors.busy;
  return PosOpsColors.ready;
}

String _tableStatusLabel(DiningTable table, AppStrings s) {
  if (scheduledTableIsLocked(
    ScheduledOrdersController.instance.orders,
    table.number,
    DateTime.now(),
  )) {
    return s.tr('محجوزة', 'Reserved');
  }
  return s.isArabic ? table.status.labelAr : table.status.labelEn;
}

String _billRequestLabel(DiningTable table, AppStrings s) {
  final payment = table.requestedPaymentMethod == 'knet'
      ? 'Knet'
      : s.tr('كاش', 'Cash');
  return s.tr(
    'طلب حساب • ${table.requestedBillTotal.toStringAsFixed(3)} ${s.currency} • $payment',
    'Bill request • ${table.requestedBillTotal.toStringAsFixed(3)} ${s.currency} • $payment',
  );
}

class _FloorTableTile extends StatefulWidget {
  const _FloorTableTile({required this.table, required this.onTap});

  final DiningTable table;
  final VoidCallback onTap;

  @override
  State<_FloorTableTile> createState() => _FloorTableTileState();
}

class _FloorTableTileState extends State<_FloorTableTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.table.isAwaitingCheck) _pulse.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _FloorTableTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.table.isAwaitingCheck) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final table = widget.table;
    final accent = _floorColor(table);
    final style = _tableCardStyle(accent);
    final s = AppStrings.of(context);
    final statusLabel = _tableStatusLabel(table, s);

    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final glow = table.isAwaitingCheck ? _pulse.value : 0.0;
        return Material(
          color: style.background,
          elevation: table.isAwaitingCheck ? 1 + glow * 2 : 0,
          shadowColor: accent.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: widget.onTap,
            hoverColor: accent.withValues(alpha: 0.06),
            splashColor: accent.withValues(alpha: 0.12),
            highlightColor: accent.withValues(alpha: 0.08),
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: style.border.withValues(
                    alpha: 0.85 + (table.isAwaitingCheck ? glow * 0.15 : 0),
                  ),
                  width: table.isAwaitingCheck ? 1.2 + glow * 0.8 : 1,
                ),
              ),
              child: child,
            ),
          ),
        );
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 4,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(12),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              table.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                height: 1.15,
                                color: style.text,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              s.tr(
                                '${table.capacity} مقاعد',
                                '${table.capacity} seats',
                              ),
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.1,
                                color: style.muted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      _StatusBadge(
                        label: statusLabel,
                        accent: accent,
                        style: style,
                      ),
                    ],
                  ),
                  const Spacer(),
                  if (table.isOccupied)
                    _OccupiedMetaLine(table: table, s: s, style: style),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.accent,
    required this.style,
  });

  final String label;
  final Color accent;
  final _TableCardStyle style;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      constraints: const BoxConstraints(maxWidth: 96),
      decoration: BoxDecoration(
        color: Color.lerp(accent, Colors.white, 0.78),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: style.border),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: style.text,
          height: 1.1,
        ),
      ),
    );
  }
}

class _OccupiedMetaLine extends StatelessWidget {
  const _OccupiedMetaLine({
    required this.table,
    required this.s,
    required this.style,
  });

  final DiningTable table;
  final AppStrings s;
  final _TableCardStyle style;

  @override
  Widget build(BuildContext context) {
    final parts = <String>[];
    final elapsed = table.elapsedLabelFor(s.isArabic);
    if (elapsed.isNotEmpty) parts.add(elapsed);
    if (table.sessionAmount > 0.0005) {
      parts.add(
        '${table.sessionAmount.toStringAsFixed(3)} ${s.currency}',
      );
    } else if (table.sessionItemCount > 0) {
      parts.add(
        s.tr(
          '${table.sessionItemCount} أصناف',
          '${table.sessionItemCount} items',
        ),
      );
    }
    if (table.currentOrderNumber.isNotEmpty) {
      parts.add('#${table.currentOrderNumber}');
    }
    if (table.isAwaitingCheck) {
      final shortBill = s.tr(
        'حساب ${table.requestedBillTotal.toStringAsFixed(3)}',
        'Bill ${table.requestedBillTotal.toStringAsFixed(3)}',
      );
      parts.add(shortBill);
    }

    if (parts.isEmpty) return const SizedBox.shrink();

    return Text(
      parts.join(' · '),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 10.5,
        height: 1.25,
        fontWeight: FontWeight.w700,
        color: style.text.withValues(alpha: 0.92),
      ),
    );
  }
}
